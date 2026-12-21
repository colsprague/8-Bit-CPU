module baud_gen #(
    // Cycles per increment for 100 MHz, 115200 Baud Rate
    parameter CYCLES = 868
) (
    input  logic clk,
    input  logic rst,

    output logic baud_tick
);

    logic [9:0] clk_tick;

    always_ff @(posedge clk) begin

        // Reset
        if (rst) begin
            clk_tick  <= 10'h0;
            baud_tick <= 1'h0;
        end

        // Increment clock tick
        else if (clk_tick != CYCLES-1) begin
            clk_tick  <= clk_tick + 10'h1;
            baud_tick <= 1'h0;
        end

        // Set baud tick, warp clock tick around
        else begin
            clk_tick  <= 10'h0;
            baud_tick <= 1'h1;
        end
    end

endmodule
