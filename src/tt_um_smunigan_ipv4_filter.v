/*
 * Copyright (c) 2026 Siddarth Muniganti
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module tt_um_smunigan_ipv4_filter (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);
    // input interface
    // ui_in[7:0] packet byte
    // uio_in[0] data valid
    // uio_in[1] packet start
    // uio_in[2] configuration load
    // protocol 1 is icmp
    // protocol 6 is tcp
    // protocol 17 is udp

    wire data_valid;
    wire packet_start;
    wire configuration_load;

    assign data_valid         = uio_in[0];
    assign packet_start       = uio_in[1];
    assign configuration_load = uio_in[2];

    // output interface
    // uo_out[0] allow
    // uo_out[1] drop
    // uo_out[2] done
    // uo_out[3] malformed header
    // uo_out[4] checksum valid
    // uo_out[5] tcp packet
    // uo_out[6] udp packet
    // uo_out[7] icmp packet

    reg allow;
    reg drop;
    reg done;
    reg malformed;
    reg checksum_valid;
    reg is_tcp;
    reg is_udp;
    reg is_icmp;

    assign uo_out[0] = allow;
    assign uo_out[1] = drop;
    assign uo_out[2] = done;
    assign uo_out[3] = malformed;
    assign uo_out[4] = checksum_valid;
    assign uo_out[5] = is_tcp;
    assign uo_out[6] = is_udp;
    assign uo_out[7] = is_icmp;

    //bidirectionals only as inputs
    assign uio_out = 8'b00000000;
    assign uio_oe  = 8'b00000000;

    //internal registers
    reg        packet_active;
    reg [4:0]  byte_index;

    reg [7:0]  high_byte;
    reg [31:0] checksum_sum;

    reg [15:0] total_length;
    reg [7:0]  protocol;
    reg [7:0]  blocked_protocol;

    reg header_error;

    //checksum folding function

    function [15:0] fold_checksum;
        input [31:0] sum;
        reg [31:0] temporary_sum;

        begin
            temporary_sum =
                {16'b0, sum[15:0]} +
                {16'b0, sum[31:16]};

            temporary_sum =
                {16'b0, temporary_sum[15:0]} +
                {16'b0, temporary_sum[31:16]};

            fold_checksum = temporary_sum[15:0];
        end
    endfunction

    //final checksum calculation

    wire [31:0] final_sum;
    wire [15:0] final_folded_sum;
    wire        final_checksum_valid;

    assign final_sum =
        checksum_sum + {16'b0, high_byte, ui_in};

    assign final_folded_sum =
        fold_checksum(final_sum);

    //valid ipv4 checksum produces ffff

    assign final_checksum_valid =
        (final_folded_sum == 16'hFFFF);

    //main packet parser
    //standard twenty byte ipv4 headers
    //headers containing options marked as malformed
    //synchronous active low reset

    always @(posedge clk) begin
        if (!rst_n) begin
            packet_active    <= 1'b0;
            byte_index       <= 5'd0;
            high_byte        <= 8'd0;
            checksum_sum     <= 32'd0;
            total_length     <= 16'd0;
            protocol         <= 8'd0;
            blocked_protocol <= 8'd1;
            header_error     <= 1'b0;

            allow            <= 1'b0;
            drop             <= 1'b0;
            done             <= 1'b0;
            malformed        <= 1'b0;
            checksum_valid   <= 1'b0;
            is_tcp           <= 1'b0;
            is_udp           <= 1'b0;
            is_icmp          <= 1'b0;
        end else begin
            //one clock done pulse

            done <= 1'b0;

            //load blocked protocol

            if (configuration_load && data_valid) begin
                blocked_protocol <= ui_in;
            end

            //start new ipv4 header

            else if (packet_start && data_valid) begin
                packet_active <= 1'b1;
                byte_index    <= 5'd1;
                high_byte     <= ui_in;
                checksum_sum  <= 32'd0;
                total_length  <= 16'd0;
                protocol      <= 8'd0;

                allow          <= 1'b0;
                drop           <= 1'b0;
                malformed      <= 1'b0;
                checksum_valid <= 1'b0;
                is_tcp         <= 1'b0;
                is_udp         <= 1'b0;
                is_icmp        <= 1'b0;

                //check ipv4 version and header length

                if ((ui_in[7:4] != 4'd4) ||
                    (ui_in[3:0] != 4'd5)) begin
                    header_error <= 1'b1;
                end else begin
                    header_error <= 1'b0;
                end
            end

            //process remaining header bytes

            else if (packet_active && data_valid) begin

                //create 16 bit checksum words

                if (byte_index[0] == 1'b0) begin
                    high_byte <= ui_in;
                end else begin
                    checksum_sum <=
                        checksum_sum +
                        {16'b0, high_byte, ui_in};
                end

                case (byte_index)

                    //total length high byte

                    5'd2: begin
                        total_length[15:8] <= ui_in;
                    end

                    //total length low byte

                    5'd3: begin
                        total_length[7:0] <= ui_in;

                        //checking minimum ipv4 packet length

                        if ({total_length[15:8], ui_in} < 16'd20)
                            header_error <= 1'b1;
                    end

                    //protocol field

                    5'd9: begin
                        protocol <= ui_in;
                    end

                    //final header byte

                    5'd19: begin
                        packet_active <= 1'b0;
                        done          <= 1'b1;

                        checksum_valid <= final_checksum_valid;
                        malformed      <= header_error;

                        if (protocol == 8'd6)
                            is_tcp <= 1'b1;
                        else
                            is_tcp <= 1'b0;

                        if (protocol == 8'd17)
                            is_udp <= 1'b1;
                        else
                            is_udp <= 1'b0;

                        if (protocol == 8'd1)
                            is_icmp <= 1'b1;
                        else
                            is_icmp <= 1'b0;

                        //allow valid packets with unblocked protocols

                        if (!header_error &&
                            final_checksum_valid &&
                            (protocol != blocked_protocol)) begin
                            allow <= 1'b1;
                            drop  <= 1'b0;
                        end else begin
                            allow <= 1'b0;
                            drop  <= 1'b1;
                        end
                    end

                    default: begin
                    end

                endcase

                if (byte_index != 5'd19)
                    byte_index <= byte_index + 5'd1;
            end
        end
    end

    //unused
    wire _unused;
    assign _unused = &{ena, uio_in[7:3], 1'b0};

endmodule

`default_nettype wire

