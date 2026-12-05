# A pseudo-terminal standing in for the knob's serial port, for knob_test.dart.
# Prints the port name, forwards stdin lines to the port, and answers "ping" like the firmware.
import os
import select
import sys

m, s = os.openpty()
print(os.ttyname(s), flush=True)
buf = b""
while True:
    r, _, _ = select.select([sys.stdin, m], [], [])
    if sys.stdin in r:
        data = os.read(sys.stdin.fileno(), 1000)  # unbuffered: select() can't see Python's buffer
        if not data:
            break
        os.write(m, data)
    if m in r:
        buf += os.read(m, 100)
        if b"ping" in buf:
            buf = b""
            os.write(m, b"pong camaro-knob 1.1\r\n")
