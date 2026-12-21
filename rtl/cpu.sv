// Program Counter: Handle address of current instruction
module pc (
    input  logic clk,
    input  logic rst,
    input  logic pc_en,

    // Allows for 2^8 = 256 instructions
    input  logic [7:0] nxt_adr,

    output logic [7:0] adr
    );

    // d-ff pushes address through
    always_ff @(posedge clk) begin
        if (rst) adr <= 8'h00;
        else if (pc_en) adr <= nxt_adr;
    end
endmodule


// Instruction Memory: Holds instructions
module i_mem (
    input  logic [7:0] adr,

    output logic [7:0] inst,
    output logic [7:0] inst_imm
    );

    // ram (256 possible 8-bit instructions)
    logic [7:0] mem [0:255];

    initial begin 
        $readmemh("program.hex", mem);
    end

    assign inst = mem[adr];
    assign inst_imm = mem[adr + 8'h1];
endmodule


// Control Unit: Output flags to control CPU based on instruction
module control_unit (
    input  logic [7:0] inst,
    input  logic carry_flag,
    input  logic zero_flag,

    output logic [3:0] opcode,
    output logic wr_en, rd_en, jmp_en, hlt,
    output logic [2:0] wr_adr, rd_adr,
    output logic [3:0] jmp_adr,

    output logic wr_mem_en, rd_mem_en,
    output logic [3:0] mem_adr,

    output logic out_wr_en
    );

    always_comb begin

        wr_en     = 1'b0;
        rd_en     = 1'b0;
        jmp_en    = 1'b0;
        hlt       = 1'b0;
        wr_adr    = 3'h0;
        rd_adr    = 3'h0;
        jmp_adr   = 4'h0;
        wr_mem_en = 1'b0;
        rd_mem_en = 1'b0;
        mem_adr   = 4'h0;
        out_wr_en = 1'b0;

        case (inst[7:4])
            (4'b0000): ;

            (4'b0001): begin
                wr_en = 1'b1;  
                wr_adr = 3'h0;
                rd_mem_en = 1'b1;
                mem_adr = inst[3:0];
            end

            (4'b0010): begin
                wr_en = 1'b1;
                wr_adr = 3'h0;
                rd_en = 1'b1;
                rd_adr = inst[2:0];
            end

            (4'b0011): begin
                wr_en = 1'b1;
                wr_adr = 3'h0;
                rd_en = 1'b1;
                rd_adr = inst[2:0];
            end

            (4'b0100): begin
                rd_en = 1'b1;
                rd_adr = 3'h0;
                wr_mem_en = 1'b1;
                mem_adr = inst[3:0]; 
            end

            (4'b0101): begin
                wr_en = 1'b1;
                wr_adr = 3'h0;
            end

            (4'b0110): begin
                jmp_en = 1'b1;
                jmp_adr = inst[3:0];
            end

            (4'b0111): begin
                if (carry_flag) jmp_en = 1'b1;
                jmp_adr = inst[3:0];
            end

            (4'b1000): begin
                if (zero_flag) jmp_en = 1'b1;
                jmp_adr = inst[3:0];
            end

            (4'b1001): begin
                rd_en = 1'b1;
                rd_adr = inst[2:0];
            end
            
            (4'b1010): begin
                rd_en = 1'b1;
                rd_mem_en = 1'b1;
                rd_adr = 3'h0;
                mem_adr = inst[3:0];
            end

            (4'b1110): begin
                out_wr_en = 1'b1; 
                rd_en = 1'b1;
                rd_adr = 3'h0;
            end

            (4'b1111): begin
                hlt = 1'b1;
            end

            default: ;
        endcase
    end

    assign opcode = inst[7:4];

endmodule



// Register File: SRC + Gen Purpose registers
module reg_file (
    input logic clk,
    input logic rst,
    input logic wr_en,
    input logic [2:0] wr_adr,
    input logic [2:0] rd_adr,
    input logic [7:0] wr_data,

    output logic [7:0] rd_data,
    output logic [7:0] src
    );

    logic [7:0] file [0:7];

    assign rd_data = file[rd_adr];
    assign src = file[3'h0];

    always_ff @(posedge clk) begin
        if (rst) begin
            for (int i = 0; i < $size(file); i++) begin
                if (i == 1) 
                    file[i] <= 8'h01; 
                else 
                    file[i] <= 8'h00;
            end
        end else if (wr_en) begin
            file[wr_adr] <= wr_data;
        end
    end
endmodule


// ALU: Perform arithmetic combinationally
module alu (
    input  logic [3:0] opcode,

    // opval MUXed to select either operand value or operand address
    input  logic [7:0] opval,
    input  logic [7:0] src,

    output logic alu_carry,
    output logic alu_zero,
    output logic [7:0] out
    );

    logic [8:0] math_res;

    always_comb begin

        out = 8'h00;
        alu_carry = 1'b0;
        math_res = 9'h000;

        case (opcode)
            (4'b0000): out = 8'h00;       // nop (no operation)

            (4'b0001): out = opval;       // lda (load src with address)

            (4'b0010): begin // add (add opval to src)
                math_res = {1'b0, src} + {1'b0, opval};
                out = math_res[7:0];
                alu_carry = math_res[8];
            end

            (4'b0011): begin // sub (subtract opval from src)
                math_res = {1'b0, src} - {1'b0, opval};
                out = math_res[7:0];
                alu_carry = math_res[8];
            end

            (4'b0100): out = src;         // sta (store src to address)

            (4'b0101): out = opval;       // ldi (load src with operand value)

            (4'b0110): out = opval;       // jmp (jump to instruction address)

            (4'b0111): out = opval;       // jc (jump to inst address if carry)

            (4'b1000): out = opval;       // jz (jump to inst address if zero)

            (4'b1001): begin              // cmp (compare src with opval)
                math_res = {1'b0, src} - {1'b0, opval};
                out = math_res[7:0];
                alu_carry = math_res[8];
            end
            
            (4'b1010): begin
                math_res = {1'b0, src} - {1'b0, opval};
                out = math_res[7:0];
                alu_carry = math_res[8];
            end
           
            
            (4'b1110): out = src;         // out (load out with src)

            (4'b1111): out = 8'h00;       // hlt (stop clk)

            default: begin
                out = 8'h00;
                alu_carry = 1'b0;
                math_res = 9'h000;
            end
        endcase
    end

    assign alu_zero = (out == 8'h00);

endmodule


// Data Memory: RAM, read + write accessible
module d_mem (
    input  logic clk,
    input  logic wr_mem_en,
    input  logic [7:0] wr_mem_data,
    input  logic [3:0] mem_adr,

    output logic [7:0] rd_mem_data
    );
    
    logic [7:0] mem [0:15];

    initial begin
        $readmemh("d_mem_init.hex", mem);
    end

    always_ff @(posedge clk) begin
        if (wr_mem_en) mem[mem_adr] <= wr_mem_data;
    end 
    
    assign rd_mem_data = mem[mem_adr];

endmodule


// Flag Register: Synchronize to clock and hold state
module flag_reg (
    input  logic clk,
    input  logic rst,
    input  logic [3:0] opcode,
    input  logic alu_carry,
    input  logic alu_zero,

    output logic carry_flag,
    output logic zero_flag
    );

    always_ff @(posedge clk) begin
        if (rst) begin
            carry_flag <= 1'b0;
            zero_flag <= 1'b0;
        end
        else if (opcode == 4'b0010 ||
                 opcode == 4'b0011 ||
                 opcode == 4'b1001 ||
                 opcode == 4'b1010) begin
                carry_flag <= alu_carry;
                zero_flag <= alu_zero;
             end
    end
endmodule


// Output Register: Synchronize to clock and hold state
module out_reg (
    input logic clk,
    input logic rst,
    input logic out_wr_en,
    input logic [7:0] out_wr_data,

    output logic [7:0] out
    );

    always_ff @(posedge clk) begin
        if (rst) out <= 8'h00;
        else if (out_wr_en) out <= out_wr_data;
    end

endmodule