# IPv4 Header-Filtering ASIC

A hardware IPv4 packet filter written in Verilog. The design reads a 20-byte
IPv4 header one byte per clock cycle, validates the header, identifies its
protocol, and decides whether the packet should be allowed or dropped.

The main design is located in
`src/tt_um_smunigan_ipv4_filter.v`.

## Features

- Processes one byte of an IPv4 header per valid clock cycle
- Supports standard 20-byte IPv4 headers
- Validates the IPv4 version and header length
- Verifies the IPv4 header checksum
- Detects malformed and undersized headers
- Identifies TCP, UDP, and ICMP packets
- Blocks a configurable IP protocol
- Produces an allow/drop decision for each header

## How It Works

The filter receives a 20-byte IPv4 header one byte at a time. As each byte
arrives, the design stores or processes the fields needed to validate the
packet.

The filter checks the following information:

- The version field must identify an IPv4 packet.
- The header length must represent a standard 20-byte header.
- The total length must not be smaller than the header.
- The IPv4 header checksum must be valid.
- The protocol field is compared with the currently blocked protocol.

A new packet begins when the packet-start and data-valid inputs are active.
After the 20th byte is processed the design signals that processing is
complete and reports its results. The blocked protocol can be changed through
the configuration input.

## Interface and Outputs

IPv4 header bytes are supplied through the 8-bit `ui_in` input. Control inputs
indicate when each byte is valid, when a packet begins, and when the blocked
protocol is changed.

Results are returned through the 8-bit `uo_out` output:

- `uo_out[0]`: `1` when the packet is allowed
- `uo_out[1]`: `1` when the packet is dropped
- `uo_out[2]`: `1` for one clock cycle when processing is complete
- `uo_out[3]`: `1` when the header is malformed
- `uo_out[4]`: `1` when the IPv4 checksum is valid
- `uo_out[5]`: `1` when the packet uses TCP
- `uo_out[6]`: `1` when the packet uses UDP
- `uo_out[7]`: `1` when the packet uses ICMP

When `uo_out[2]` becomes `1`, the other output bits contain the result for the
completed header.

## Protocol Identification

The IPv4 protocol field is used to identify ICMP (1), TCP (6),
and UDP (17). The filter can be configured to block one protocol
number. A valid packet using the configured protocol is marked for dropping.

The blocked protocol defaults to ICMP after reset. Other protocol numbers can
also be configured for blocking, although only ICMP, TCP, and UDP have
dedicated identification outputs.

## Verification

The design was verified with a Python testbench built using cocotb. The
testbench covers:

- Valid IPv4 packets
- TCP, UDP, and ICMP identification
- Configured protocol blocking
- Corrupted IPv4 checksums
- Invalid IPv4 version fields
- Invalid header lengths
- Total-length values below 20 bytes
- Protocol reconfiguration between packets

GTKWave was used to inspect internal signals and debug simulation behavior.

## ASIC Implementation

The design was synthesized and physically implemented with LibreLane using the
SkyWater SKY130 PDK.

## Repository Structure

- `src/tt_um_smunigan_ipv4_filter.v` — main Verilog design
- `test/` — cocotb testbench and simulation files
- `docs/info.md` — overview of how the design works and instructions for testing it
- `info.yaml` — Tiny Tapeout project configuration

## Tiny Tapeout

This project was submitted to the
[Tiny Tapeout SKY26c shuttle](https://app.tinytapeout.com/projects/5680)
for fabrication. Tiny Tapeout provides a platform for manufacturing small
digital and analog designs on a real chip.

## Author

Siddarth Muniganti
