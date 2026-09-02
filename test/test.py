# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-License-Identifier: Apache-2.0

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles

# bit positions in uio_in
DATA_VALID  = 1 << 0
PACKET_START = 1 << 1
CFG_LOAD    = 1 << 2


def ipv4_checksum(hdr):
    """one's complement ipv4 header checksum."""
    s = 0
    for i in range(0, 20, 2):
        s += (hdr[i] << 8) + hdr[i + 1]
    while s >> 16:
        s = (s & 0xFFFF) + (s >> 16)
    return (~s) & 0xFFFF


def build_header(protocol, total_length=20, version_ihl=0x45, bad_checksum=False):
    hdr = bytearray(20)
    hdr[0] = version_ihl
    hdr[1] = 0x00
    hdr[2] = (total_length >> 8) & 0xFF
    hdr[3] = total_length & 0xFF
    hdr[4], hdr[5] = 0x12, 0x34          #identification
    hdr[6], hdr[7] = 0x40, 0x00          #flags/frag offset
    hdr[8] = 0x40                        #TTL
    hdr[9] = protocol
    hdr[10], hdr[11] = 0, 0              #checksum placeholder
    hdr[12:16] = bytes([192, 168, 1, 1]) #src ip
    hdr[16:20] = bytes([192, 168, 1, 2]) #dst ip
    chk = ipv4_checksum(hdr)
    if bad_checksum:
        chk ^= 0xFFFF
    hdr[10] = (chk >> 8) & 0xFF
    hdr[11] = chk & 0xFF
    return bytes(hdr)


async def reset(dut):
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 1)


async def send_header(dut, hdr):
    """streaming 20 header bytes in one per clock cycle."""
    for i, b in enumerate(hdr):
        dut.ui_in.value = b
        dut.uio_in.value = DATA_VALID | (PACKET_START if i == 0 else 0)
        await ClockCycles(dut.clk, 1)
    dut.uio_in.value = 0
    # give the combinational done/allow/drop signals one more cycle to settle
    await ClockCycles(dut.clk, 1)


async def load_blocked_protocol(dut, protocol):
    dut.ui_in.value = protocol
    dut.uio_in.value = CFG_LOAD | DATA_VALID
    await ClockCycles(dut.clk, 1)
    dut.uio_in.value = 0
    await ClockCycles(dut.clk, 1)


def decode(dut):
    v = int(dut.uo_out.value)
    return {
        "allow": v & 1,
        "drop": (v >> 1) & 1,
        "done": (v >> 2) & 1,
        "malformed": (v >> 3) & 1,
        "checksum_valid": (v >> 4) & 1,
        "is_tcp": (v >> 5) & 1,
        "is_udp": (v >> 6) & 1,
        "is_icmp": (v >> 7) & 1,
    }


@cocotb.test()
async def test_project(dut):
    dut._log.info("Start")

    clock = Clock(dut.clk, 10, unit="us")
    cocotb.start_soon(clock.start())

    await reset(dut)

    dut._log.info("TCP packet, valid checksum, default config -> expect allow")
    await send_header(dut, build_header(protocol=6))
    out = decode(dut)
    assert out["done"] == 1
    assert out["allow"] == 1 and out["drop"] == 0
    assert out["checksum_valid"] == 1
    assert out["malformed"] == 0
    assert out["is_tcp"] == 1

    dut._log.info("UDP packet, valid checksum -> expect allow")
    await send_header(dut, build_header(protocol=17))
    out = decode(dut)
    assert out["allow"] == 1 and out["drop"] == 0
    assert out["is_udp"] == 1

    dut._log.info("ICMP packet -> expect drop (blocked by default reset value)")
    await send_header(dut, build_header(protocol=1))
    out = decode(dut)
    assert out["allow"] == 0 and out["drop"] == 1
    assert out["is_icmp"] == 1
    assert out["checksum_valid"] == 1  # checksum itself is fine, just blocked

    dut._log.info("Bad checksum -> expect drop, checksum_valid=0")
    await send_header(dut, build_header(protocol=6, bad_checksum=True))
    out = decode(dut)
    assert out["allow"] == 0 and out["drop"] == 1
    assert out["checksum_valid"] == 0

    dut._log.info("total_length < 20 -> expect malformed, drop")
    await send_header(dut, build_header(protocol=6, total_length=10))
    out = decode(dut)
    assert out["malformed"] == 1
    assert out["allow"] == 0 and out["drop"] == 1

    dut._log.info("bad version -> expect malformed, drop")
    await send_header(dut, build_header(protocol=6, version_ihl=0x55))
    out = decode(dut)
    assert out["malformed"] == 1
    assert out["allow"] == 0 and out["drop"] == 1

    dut._log.info("reconfigure blocked_protocol to TCP(6), then re-test")
    await load_blocked_protocol(dut, 6)

    await send_header(dut, build_header(protocol=6))
    out = decode(dut)
    assert out["allow"] == 0 and out["drop"] == 1  # TCP now blocked

    await send_header(dut, build_header(protocol=1))
    out = decode(dut)
    assert out["allow"] == 1 and out["drop"] == 0  # ICMP now allowed

    dut._log.info("All checks passed")
