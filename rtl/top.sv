module top (
    input  logic       clk,
    input  logic       rst,        // active-high reset
    input  logic       rx,
    output logic       tx,
    output logic [7:0] disp_out,
    output logic       rx_error,   // optional board status LED hookup
    output logic       tx_busy,    // optional board status LED hookup
    output logic [3:0] an_n,
    output logic [6:0] seg_n,
    output logic       dp_n
);

    logic [7:0] nxt_adr;
    logic [7:0] adr;
    logic [7:0] inst;
    logic [7:0] inst_imm;

    logic [3:0] opcode;
    logic       wr_en, rd_en, jmp_en, hlt;
    logic [2:0] wr_adr, rd_adr;
    logic [3:0] jmp_adr;
    logic       wr_mem_en, rd_mem_en;
    logic [3:0] mem_adr;
    logic       out_wr_en;

    logic [7:0] wr_data;
    logic [7:0] opval;
    logic [7:0] rd_data;
    logic [7:0] src;

    logic [7:0] rd_mem_data;
    logic [7:0] d_mem_rd_data;
    logic [7:0] alu_out;
    logic       alu_carry;
    logic       alu_zero;
    logic       carry_flag;
    logic       zero_flag;

    logic       pc_en;

    // MMIO & UART signals
    logic       d_mem_wr_en;
    logic       tx_wr_en;
    logic       tx_start;
    logic [7:0] tx_data;

    logic [7:0] uart_rx_data;
    logic       uart_rx_valid;
    logic [7:0] rx_latched;
    logic       rx_avail;
    logic       rx_read_pulse;

    // Next-PC and halt control
    assign pc_en = ~hlt;
    
    always_comb begin
        if (jmp_en && (opcode == 4'b0110)) begin
            nxt_adr = inst_imm;                    // JMP: 8-bit target at adr + 1
        end else if (jmp_en && (opcode == 4'b1000)) begin
            nxt_adr = inst_imm;                    // JZ taken (jmp_en is already gated by zero_flag)
        end else if (opcode == 4'b1000) begin
            nxt_adr = adr + 8'h02;                 // JZ not taken: skip immediate byte
        end else if (jmp_en && (opcode == 4'b0111)) begin
            nxt_adr = inst_imm;                    // JC taken (jmp_en is already gated by carry_flag)
        end else if (opcode == 4'b0111) begin
            nxt_adr = adr + 8'h02;                 // JC not taken: skip immediate byte
        end else begin
            nxt_adr = adr + 8'h01;
        end
    end
    
    // Write-back data mux (into reg_file) and ALU operand mux (opval)
    always_comb begin
        wr_data = 8'h00;
        opval   = 8'h00;

        case (opcode)
            4'b0001: wr_data = rd_mem_data;         // LDA
            4'b0101: wr_data = {4'h0, inst[3:0]};   // LDI
            4'b0010,
            4'b0011: wr_data = alu_out;             // ADD, SUB
            default: wr_data = 8'h00;
        endcase

        case (opcode)
            4'b0001: opval = rd_mem_data;           // LDA
            4'b0101: opval = {4'h0, inst[3:0]};   // LDI
            4'b0010,
            4'b0011,
            4'b1001: opval = rd_data;               // ADD, SUB, CMP
            4'b1010: opval = rd_mem_data;           // CMPM
            default: opval = 8'h00;
        endcase
    end

    // MMIO address decode:
    //   4'h0..4'hC -> d_mem
    //   4'hD       -> rx_avail (new byte has arrived)
    //   4'hE       -> UART RX (read latched byte, clear ready flag on read)
    //   4'hF       -> UART TX (write byte to transmit)
    assign d_mem_wr_en   = wr_mem_en && (mem_adr != 4'hE) && (mem_adr != 4'hF);
    assign tx_wr_en      = wr_mem_en && (mem_adr == 4'hF);
    assign rx_read_pulse = rd_mem_en && (mem_adr == 4'hE);

    always_ff @(posedge clk) begin
        if (rst) begin
            tx_start   <= 1'b0;
            tx_data    <= 8'h00;
            rx_latched <= 8'h00;
            rx_avail   <= 1'b0;
        end else begin
            // Pulse tx_start for one clock when CPU writes 4'hF and transmitter is idle
            tx_start <= tx_wr_en && ~tx_busy;
            if (tx_wr_en && ~tx_busy) begin
                tx_data <= src;
            end

            // Latch incoming valid RX byte; hold until read from 4'hE
            if (uart_rx_valid && ~rx_error) begin
                rx_latched <= uart_rx_data;
                rx_avail   <= 1'b1;
            end else if (rx_read_pulse) begin
                rx_avail   <= 1'b0;
            end
        end
    end

    always_comb begin
        if (mem_adr == 4'hE)
            rd_mem_data = rx_avail ? rx_latched : 8'h00;
        else if (mem_adr == 4'hD)
            rd_mem_data = {7'b0000000, rx_avail};
        else
            rd_mem_data = d_mem_rd_data;
    end

    pc pc_i (
        .clk     (clk),
        .rst     (rst),
        .pc_en   (pc_en),
        .nxt_adr (nxt_adr),
        .adr     (adr)
    );

    i_mem i_mem_i (
        .adr  (adr),
        .inst (inst),
        .inst_imm (inst_imm)
    );

    control_unit control_unit_i (
        .inst       (inst),
        .carry_flag (carry_flag),
        .zero_flag  (zero_flag),
        .opcode     (opcode),
        .wr_en      (wr_en),
        .rd_en      (rd_en),
        .jmp_en     (jmp_en),
        .hlt        (hlt),
        .wr_adr     (wr_adr),
        .rd_adr     (rd_adr),
        .jmp_adr    (jmp_adr),
        .wr_mem_en  (wr_mem_en),
        .rd_mem_en  (rd_mem_en),
        .mem_adr    (mem_adr),
        .out_wr_en  (out_wr_en)
    );

    reg_file reg_file_i (
        .clk     (clk),
        .rst     (rst),
        .wr_en   (wr_en),
        .wr_adr  (wr_adr),
        .rd_adr  (rd_adr),
        .wr_data (wr_data),
        .rd_data (rd_data),
        .src     (src)
    );

    alu alu_i (
        .opcode    (opcode),
        .opval     (opval),
        .src       (src),
        .alu_carry (alu_carry),
        .alu_zero  (alu_zero),
        .out       (alu_out)
    );

    d_mem d_mem_i (
        .clk         (clk),
        .wr_mem_en   (d_mem_wr_en),
        .wr_mem_data (src),
        .mem_adr     (mem_adr),
        .rd_mem_data (d_mem_rd_data)
    );

    flag_reg flag_reg_i (
        .clk        (clk),
        .rst        (rst),
        .opcode     (opcode),
        .alu_carry  (alu_carry),
        .alu_zero   (alu_zero),
        .carry_flag (carry_flag),
        .zero_flag  (zero_flag)
    );

    out_reg out_reg_i (
        .clk         (clk),
        .rst         (rst),
        .out_wr_en   (out_wr_en),
        .out_wr_data (src),
        .out         (disp_out)
    );

    uart uart_i (
        .clk       (clk),
        .rst       (rst),
        .rx        (rx),
        .rx_data   (uart_rx_data),
        .rx_valid  (uart_rx_valid),
        .rx_error  (rx_error),
        .tx_start  (tx_start),
        .tx_data   (tx_data),
        .tx        (tx),
        .tx_busy   (tx_busy)
    );

    // 7-Segment Display    
    assign an_n = 4'b1110; // Enable rightmost digit (active-low)
    
    always_comb begin
        case (disp_out)
            8'h53: seg_n = 7'b0010010; // 'S' (a, f, g, c, d on)
            8'h4F: seg_n = 7'b1000000; // 'O' (a, b, c, d, e, f on)
            8'h48: seg_n = 7'b0001001; // 'H' (b, c, e, f, g on)
            8'h49: seg_n = 7'b1111001; // 'I' (b, c on)
            default: seg_n = 7'b1111111; // Blank
        endcase
    end

    assign dp_n = 1'b1;

endmodule