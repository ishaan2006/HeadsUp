"""Read (and optionally send to) the belt's USB serial port at 115200 baud using only the standard library.
Usage: python3 belt/tools/serial_io.py <port> <seconds> <outfile> [send-string]
"""
import os, select, sys, termios, time

def main():
    port, secs, out = sys.argv[1], float(sys.argv[2]), sys.argv[3]
    send = sys.argv[4].encode() if len(sys.argv) > 4 else b""
    fd = os.open(port, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    a = termios.tcgetattr(fd)
    a[0] = 0; a[1] = 0; a[3] = 0
    a[2] = termios.CS8 | termios.CREAD | termios.CLOCAL
    a[4] = a[5] = termios.B115200
    a[6][termios.VMIN] = 0; a[6][termios.VTIME] = 0
    termios.tcsetattr(fd, termios.TCSANOW, a)
    if send:
        os.write(fd, send)
    end = time.time() + secs
    with open(out, "wb") as f:
        while time.time() < end:
            r, _, _ = select.select([fd], [], [], 0.2)
            if r:
                f.write(os.read(fd, 4096)); f.flush()
    os.close(fd)

if __name__ == "__main__":
    main()
