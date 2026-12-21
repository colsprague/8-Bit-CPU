module uart(
    input logic clk,
    input logic rst,
    
    // Receiving End
    input logic rx,
    
    output logic [7:0] rx_data,
    output logic rx_valid,
    output logic rx_error,
    
    // Transmitting End
    input logic tx_start,
    input logic [7:0] tx_data,
    
    output logic tx,
    output logic tx_busy
);

    // Shared wire between RX and TX
    logic baud_tick;

    // Instantiate Baud Tick (115200 Baud Rate)
    baud_gen baud_gen_shared(
        .clk       (clk),
        .rst     (rst),
        .baud_tick (baud_tick)
    );
    // Instantiate RX Module
    uart_rx receiver(
        .clk       (clk),
        .rst       (rst),
        .baud_tick (baud_tick),
        .rx        (rx),
        .rx_data   (rx_data),
        .rx_valid  (rx_valid),
        .rx_error  (rx_error)
    );
    
    // Instantiate TX Module
    uart_tx transmitter(
        .clk       (clk),
        .rst       (rst),
        .baud_tick (baud_tick),
        .tx_start  (tx_start),
        .tx_data   (tx_data),
        .tx        (tx),
        .tx_busy   (tx_busy)
    );
endmodule

// ------------------ //
// UART Receiving End //
// ------------------ //

module uart_rx(
    input logic clk,
    input logic baud_tick,
    input logic rst,
    input logic rx,

    output logic [7:0] rx_data,
    output logic rx_valid,
    output logic rx_error
);

    // FSM State Enumeration
    typedef enum logic [2:0] {
        IDLE   = 3'b000,
        START  = 3'b001,
        DATA   = 3'b010,
        PARITY = 3'b011,
        STOP   = 3'b100
    } state_t;

    state_t cur_state, next_state;

    logic [2:0] bit_idx, next_bit_idx;
    logic [7:0] next_rx_data;
    logic received_parity, next_received_parity;

    // Synchronous Transition
    always_ff @(posedge clk) begin
        if (rst) begin
            cur_state       <= IDLE;
            bit_idx         <= 3'h0;
            rx_data         <= 8'h0;
            received_parity <= 1'h0;
        end else begin
            cur_state       <= next_state;
            bit_idx         <= next_bit_idx;
            rx_data         <= next_rx_data;
            received_parity <= next_received_parity;
        end
    end

    // Next-State Logic
    always_comb begin

        // Safety: Prevent Latches
        next_state           = cur_state;
        next_bit_idx         = bit_idx;
        next_rx_data         = rx_data;
        next_received_parity = received_parity;

        case (cur_state)

            IDLE: begin
                next_bit_idx = 3'h0;
                if (~rx) next_state = START;
            end

            START: if (baud_tick) next_state = DATA;

            DATA: begin
                if (baud_tick) begin
                    next_rx_data[bit_idx] = rx;
                    if (bit_idx == 3'h7) next_state = PARITY;
                    else next_bit_idx = bit_idx + 3'h1;
                end
            end

            PARITY: begin
                if (baud_tick) begin
                    next_received_parity = rx;
                    next_state = STOP;
                end
            end

            STOP: if (baud_tick) begin
                next_state = IDLE;
            end

            default: next_state = IDLE;
        endcase
    end

    // Output Logic
    always_comb begin

        // Safety: Prevent Latches
        rx_valid = 1'b0;
        rx_error = 1'b0;

        if (cur_state == STOP && baud_tick) begin
            // 1. Check Stop Bit (Must be 1)
            // 2. Check Even Parity
            if (~rx || ((^rx_data) ^ received_parity)) begin
                rx_error = 1'b1;
                rx_valid = 1'b0;
            end else begin
                rx_error = 1'b0;
                rx_valid = 1'b1;
            end
        end
    end
endmodule


// --------------------- //
// UART Transmitting End //
// --------------------- //

module uart_tx(
    input  logic clk,
    input  logic baud_tick,
    input  logic rst,
    input  logic tx_start,
    input  logic [7:0] tx_data,

    output logic tx,
    output logic tx_busy
);

    // FSM State Enumeration
    typedef enum logic [2:0] {
        IDLE   = 3'b000,
        START  = 3'b001,
        DATA   = 3'b010,
        PARITY = 3'b011,
        END    = 3'b100
    } state_t;

    state_t cur_state, next_state;

    logic next_tx;
    logic [2:0] bit_idx, next_bit_idx;

    // Synchronous Transition
    always_ff @(posedge clk) begin
        if (rst) begin
            cur_state   <= IDLE;
            bit_idx <= 3'h0;
            tx          <= 1'b1;
        end else begin
            cur_state   <= next_state;
            bit_idx <= next_bit_idx;
            tx          <= next_tx;
        end
    end

    // Next-State Logic
    always_comb begin

        // Safety: Prevent Latches
        next_state   = cur_state;
        next_bit_idx = bit_idx;

        case (cur_state)

            IDLE: begin
                next_bit_idx = 3'h0;
                if (tx_start) next_state = START;
            end

            START: if (baud_tick) next_state = DATA;

            DATA: begin
                if (baud_tick) begin
                    if (bit_idx == 3'h7) next_state = PARITY;
                    else next_bit_idx = bit_idx + 3'h1;
                end
            end

            PARITY: if (baud_tick) next_state = END;

            END: if (baud_tick) next_state = IDLE;

            default: next_state = IDLE;

        endcase
    end

    // Output Logic
    always_comb begin

        // Safety: Prevent Latches
        next_tx = 1'b1;

        case (cur_state)
            IDLE:    next_tx = 1'b1;
            START:   next_tx = 1'b0;
            DATA:    next_tx = tx_data[bit_idx];
            PARITY:  next_tx = ^tx_data;
            END:     next_tx = 1'b1;
            default: next_tx = 1'b1;
        endcase
    end

    assign tx_busy = (cur_state != IDLE);

endmodule
