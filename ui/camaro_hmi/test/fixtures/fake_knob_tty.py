# A pseudo-terminal standing in for the knob's serial port, for knob_test.dart.
# Prints the port name, forwards stdin lines to the port, answers "ping" like the firmware, and
# prints every line the app sends as "got <line>".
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
        while b"\n" in buf:
            line, buf = buf.split(b"\n", 1)
            line = line.strip().decode()
            print("got " + line, flush=True)
            if line == "ping":
                os.write(m, b"pong camaro-knob 1.2\r\n")
