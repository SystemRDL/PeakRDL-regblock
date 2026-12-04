import io
import contextlib

from systemrdl.messages import RDLCompileError

from ..lib.base_testcase import BaseTestCase

class TestValidationErrors(BaseTestCase):
    def setUp(self) -> None:
        # Stub usual pre-test setup
        pass

    def assert_validate_error(self, rdl_file: str, err_regex: str) -> str:
        self.rdl_file = rdl_file
        f = io.StringIO()
        with contextlib.redirect_stderr(f):
            with self.assertRaises(RDLCompileError):
                self.export_regblock()
        stderr = f.getvalue()
        self.assertRegex(stderr, err_regex)
        return stderr


    def test_unaligned_reg(self) -> None:
        self.assert_validate_error(
            "unaligned_reg.rdl",
            "Unaligned registers are not supported. Address offset of instance 'x' must be a multiple of 4",
        )

    def test_unaligned_stride(self) -> None:
        self.assert_validate_error(
            "unaligned_stride.rdl",
            "Unaligned registers are not supported. Address stride of instance array 'x' must be a multiple of 4",
        )

    def test_bad_external_ref(self) -> None:
        self.assert_validate_error(
            "external_ref.rdl",
            "Property is assigned a reference that points to a component not internal to the regblock being exported",
        )

    def test_sharedextbus_not_supported(self) -> None:
        self.assert_validate_error(
            "sharedextbus.rdl",
            "This exporter does not support enabling the 'sharedextbus' property yet",
        )

    def test_inconsistent_accesswidth(self) -> None:
        self.assert_validate_error(
            "inconsistent_accesswidth.rdl",
            r"(?s)Multi-word register 'regblock.y' has regwidth 32 bits and accesswidth 16 bits.*"
            r"32-bit CPU bus \(the accesswidth of 'regblock.x'\).*set accesswidth = 32.*"
            r"the 32-bit data width comes from the accesswidth of 'regblock.x'",
        )

    def test_invalid_data_width(self) -> None:
        for width in (-8, 0, 4, 24):
            with self.subTest(data_width=width):
                self.data_width = width
                self.assert_validate_error(
                    "data_width.rdl",
                    rf"--data-width must be a power of two of at least 8 bits, got {width}",
                )

    def test_data_width_too_narrow(self) -> None:
        self.data_width = 16
        stderr = self.assert_validate_error(
            "data_width.rdl",
            r"--data-width 16.*'regblock.x'.*accesswidth is 32 bits",
        )
        self.assertIn("--data-width 32", stderr)

    def test_data_width_inconsistent_accesswidth(self) -> None:
        self.data_width = 64
        self.assert_validate_error(
            "data_width_wide.rdl",
            r"'regblock.x'.*regwidth 64 bits.*accesswidth 32 bits.*"
            r"64-bit CPU bus.*set by --data-width.*set accesswidth = 64.*change --data-width to 32",
        )

    def test_external_only_data_width_warning(self) -> None:
        self.rdl_file = "data_width_external.rdl"
        f = io.StringIO()
        with contextlib.redirect_stderr(f):
            self.export_regblock()
        stderr = f.getvalue()
        self.assertRegex(stderr, r"Unable to infer.*'regblock'")
        for name in ("a", "b", "c"):
            self.assertIn(f"'{name}' is external, so it is not scanned", stderr)
        self.assertIn("and 1 more external components", stderr)
        self.assertIn("Assuming 32 bits", stderr)
        self.assertIn("--data-width (data_width in the Python API)", stderr)
        self.assertEqual(self.exporter.ds.cpuif_data_width, 32)

    def test_external_only_data_width_override(self) -> None:
        self.rdl_file = "data_width_external.rdl"
        self.data_width = 64
        f = io.StringIO()
        with contextlib.redirect_stderr(f):
            self.export_regblock()
        self.assertNotIn("Unable to infer", f.getvalue())
        self.assertEqual(self.exporter.ds.cpuif_data_width, 64)

    def test_data_width_wider_than_register(self) -> None:
        self.rdl_file = "data_width.rdl"
        self.data_width = 64
        self.export_regblock()
        self.assertEqual(self.exporter.ds.cpuif_data_width, 64)

    def test_unbuffered_wide_w_fields(self) -> None:
        self.assert_validate_error(
            "unbuffered_wide_fields.rdl",
            "Software-writable field 'xf' shall not span"
            " multiple software-accessible subwords. Consider enabling"
            " write double-buffering",
        )

    def test_unbuffered_wide_r_fields(self) -> None:
        self.assert_validate_error(
            "unbuffered_wide_fields.rdl",
            "The field 'yf' spans multiple software-accessible"
            " subwords and is modified on-read, making it impossible to"
            " access its value correctly. Consider enabling read"
            " double-buffering.",
        )

    def test_multiple_unconditional_assigns(self) -> None:
        self.assert_validate_error(
            "multiple_unconditional_assigns.rdl",
            "Field has multiple conflicting properties that unconditionally set its state",
        )

    def test_unsynth_reset1(self) -> None:
        self.assert_validate_error(
            "unsynth_reset1.rdl",
            "A field that uses an asynchronous reset cannot use a dynamic reset value. This is not synthesizable.",
        )

    def test_unsynth_reset2(self) -> None:
        self.default_reset_async = True
        self.assert_validate_error(
            "unsynth_reset2.rdl",
            "A field that uses an asynchronous reset cannot use a dynamic reset value. This is not synthesizable.",
        )

    def test_fixedpoint_counter(self) -> None:
        self.assert_validate_error(
            "fixedpoint_counter.rdl",
            "Fixed-point representations are not supported for counter fields.",
        )

    def test_fixedpoint_enum(self) -> None:
        self.assert_validate_error(
            "fixedpoint_enum.rdl",
            "Fixed-point representations are not supported for fields encoded as an enum.",
        )

    def test_fixedpoint_inconsistent_width(self) -> None:
        self.assert_validate_error(
            "fixedpoint_inconsistent_width.rdl",
            r"Number of integer bits \(4\) plus number of fractional bits \(5\) must be equal to the width of the component \(8\).",
        )

    def test_signed_counter(self) -> None:
        self.assert_validate_error(
            "signed_counter.rdl",
            "The property is_signed=true is not supported for counter fields.",
        )

    def test_signed_enum(self) -> None:
        self.assert_validate_error(
            "signed_enum.rdl",
            "The property is_signed=true is not supported for fields encoded as an enum."
        )
