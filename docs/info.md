
## How it works

This project streams in a 20 byte IPv4 header one byte per clock cycle and decides whether to allow or drop the packet. It checks the header for errors, verifies the checksum, and identifies the protocol as TCP, UDP, or ICMP. After the final byte it outputs its decision based on whether the header is valid, has a valid checksum, and doesn't match the blocked protocol. Which protocol is blocked can be configured (ICMP by default).

## How to test

Drive `ui_in` with the bytes of a 20-byte IPv4 header, one byte per valid clock
cycle. Keep `uio_in[0]` (data valid) high while sending consecutive bytes. Set
`uio_in[1]` (packet start) high while sending the first byte.

After the 20th byte is processed, `uo_out[2]` (done) becomes high for one
clock cycle. The remaining `uo_out` bits report whether the packet is allowed
or dropped, whether the header is malformed, whether the checksum is valid, and
whether the protocol is TCP, UDP, or ICMP.

To select a different blocked protocol, place its protocol number on `ui_in` and
set both `uio_in[2]` (configuration load) and `uio_in[0]` (data valid) high for
one clock cycle. The protocol numbers are 1 for ICMP, 6 for TCP, and 17 for UDP.

## External hardware

None.
