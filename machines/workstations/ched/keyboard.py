"""Swap Fn and left Alt in the Framework 13 Lilac EC's volatile keymap."""
import fcntl
import struct
import sys

# Linux CROS_EC_DEV_IOCXCMD and Framework EC_CMD_UPDATE_KEYBOARD_MATRIX.
# FrameworkComputer/EmbeddedController de3833d, zephyr/program/framework/
# include/board_host_command.h and src/keyboard_customization_13.c
COMMAND = struct.Struct("<5I")
MATRIX = struct.Struct("<IIBBHBBH120x")  # two entries out of 32
DEFAULT = (0x00FF, 0x0011)
SWAPPED = DEFAULT[::-1]


def matrix(ec, keys=None):
    # Send both positions together so a partial swap cannot drop a modifier.
    fn, alt = keys or (0, 0)
    data = bytearray(COMMAND.pack(0, 0x3E0C, MATRIX.size, MATRIX.size, 0))
    data.extend(MATRIX.pack(2, int(keys is not None), 2, 2, fn, 1, 3, alt))
    size = fcntl.ioctl(ec, 0xC014EC00, data)
    if size != MATRIX.size or COMMAND.unpack_from(data)[4]:
        raise RuntimeError("Keyboard matrix command failed")
    count, _, r1, c1, fn, r2, c2, alt = MATRIX.unpack_from(data, COMMAND.size)
    if (count, r1, c1, r2, c2) != (2, 2, 2, 1, 3):
        raise RuntimeError("Unexpected keyboard matrix response")
    return fn, alt


target = {"apply": SWAPPED, "restore": DEFAULT}[sys.argv[1]]
with open("/dev/cros_ec", "rb") as ec:
    current = matrix(ec)
    if current not in (DEFAULT, SWAPPED):
        sys.exit(f"Leaving unknown Fn and Alt mapping unchanged: {current}")
    if current != target:
        matrix(ec, target)
        if matrix(ec) != target:
            sys.exit("Could not verify Fn and Alt mapping")
