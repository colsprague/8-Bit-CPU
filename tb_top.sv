`timescale 1ns / 1ps

module tb_top;

    localparam int CLK_PERIOD = 10;       // 100 MHz -> 10 ns period
    localparam int BAUD_CLKS  = 868;      // ~100e6 / 115200

    logic       clk;
    logic       rst;
    logic       rx;
    logic       tx;
    logic [7:0] disp_out;
    logic       rx_error;
    logic       tx_busy;

    top dut (
        .clk      (clk),
        .rst      (rst),
        .rx       (rx),
        .tx       (tx),
        .disp_out (disp_out),
        .rx_error (rx_error),
        .tx_busy  (tx_busy)
    );

    initial begin
        clk = 1'b0;
        forever #(CLK_PERIOD / 2) clk = ~clk;
    end

    task automatic wait_clks(input int n);
        repeat (n) @(posedge clk);
    endtask

    // 1 start bit (0), 8 data bits (LSB first), 1 even parity bit, 1 stop bit (1)
    task automatic send_uart_byte(input logic [7:0] data);
        int i;
        logic even_parity;
        begin
            even_parity = ^data;

            rx = 1'b0; // start bit
            wait_clks(BAUD_CLKS);

            for (i = 0; i < 8; i++) begin
                rx = data[i];
                wait_clks(BAUD_CLKS);
            end

            rx = even_parity; // even parity bit
            wait_clks(BAUD_CLKS);

            rx = 1'b1; // stop bit
            wait_clks(BAUD_CLKS);
        end
    endtask

    // Log UART events, reads from 0xE, branches/writes, and output changes
    always @(posedge clk) begin
        if (!rst) begin

                $display("[%0t ns] PC=0x%02h INST=0x%02h SRC=0x%02h ALU=0x%02h Z=%b d0=0x%02h | u_val=%b u_err=%b u_dat=0x%02h | rx_av=%b rx_lat=0x%02h rd_pls=%b | wr_en=%b out_en=%b DISP=0x%02h",
                         $time,
                         dut.adr,
                         dut.inst,
                         dut.src,
                         dut.alu_out,
                         dut.zero_flag,
                         dut.d_mem_i.mem[0],
                         dut.uart_rx_valid,
                         rx_error,
                         dut.uart_rx_data,
                         dut.rx_avail,
                         dut.rx_latched,
                         dut.rx_read_pulse,
                         dut.wr_mem_en,
                         dut.out_wr_en,
                         disp_out);
        end
    end

    initial begin
        rst = 1'b1;
        rx  = 1'b1;

        wait_clks(5);
        @(negedge clk);
        rst = 1'b0;

        // Check memory initialization from program.hex and d_mem_init.hex
        $display("=== Memory Init Check ===");
        $display("i_mem[0..15] = %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h",
                 dut.i_mem_i.mem[0],  dut.i_mem_i.mem[1],  dut.i_mem_i.mem[2],  dut.i_mem_i.mem[3],
                 dut.i_mem_i.mem[4],  dut.i_mem_i.mem[5],  dut.i_mem_i.mem[6],  dut.i_mem_i.mem[7],
                 dut.i_mem_i.mem[8],  dut.i_mem_i.mem[9],  dut.i_mem_i.mem[10], dut.i_mem_i.mem[11],
                 dut.i_mem_i.mem[12], dut.i_mem_i.mem[13], dut.i_mem_i.mem[14], dut.i_mem_i.mem[15]);
        $display("d_mem[0..15] = %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h",
                 dut.d_mem_i.mem[0],  dut.d_mem_i.mem[1],  dut.d_mem_i.mem[2],  dut.d_mem_i.mem[3],
                 dut.d_mem_i.mem[4],  dut.d_mem_i.mem[5],  dut.d_mem_i.mem[6],  dut.d_mem_i.mem[7],
                 dut.d_mem_i.mem[8],  dut.d_mem_i.mem[9],  dut.d_mem_i.mem[10], dut.d_mem_i.mem[11],
                 dut.d_mem_i.mem[12], dut.d_mem_i.mem[13], dut.d_mem_i.mem[14], dut.d_mem_i.mem[15]);

        // Allow time for full 11-bit frames (11 * 868 * 10 ns ≈ 95.5 us per byte)
        wait_clks(200);

        $display("--- Sending '.' (0x2E) #1 ---");
        send_uart_byte(8'h2E);
        wait_clks(400);

        $display("--- Sending '.' (0x2E) #2 ---");
        send_uart_byte(8'h2E);
        wait_clks(400);

        $display("--- Sending '.' (0x2E) #3 ---");
        send_uart_byte(8'h2E);
        wait_clks(400);

        $display("--- Sending ' ' (0x20) ---");
        send_uart_byte(8'h20);
        wait_clks(600);

        $display("=== Final State at %0t ns ===", $time);
        $display("d_mem[0..8] = %h %h %h %h %h %h %h %h %h",
                 dut.d_mem_i.mem[0], dut.d_mem_i.mem[1], dut.d_mem_i.mem[2],
                 dut.d_mem_i.mem[3], dut.d_mem_i.mem[4], dut.d_mem_i.mem[5],
                 dut.d_mem_i.mem[6], dut.d_mem_i.mem[7], dut.d_mem_i.mem[8]);
        $display("disp_out = 0x%02h | hlt = %b", disp_out, dut.hlt);
        $finish;
    end

endmodule
