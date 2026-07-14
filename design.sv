module debounce #(
    parameter DEBOUNCE_LIMIT = 16
)(
    input  wire clk,
    input  wire rst,
    input  wire btn_in,
    output reg  btn_pulse
);
    reg [$clog2(DEBOUNCE_LIMIT+1)-1:0] count;
    reg btn_sync0, btn_sync1;
    reg btn_stable;
    reg btn_stable_d;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            btn_sync0 <= 1'b0;
            btn_sync1 <= 1'b0;
        end else begin
            btn_sync0 <= btn_in;
            btn_sync1 <= btn_sync0;
        end
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            count      <= 0;
            btn_stable <= 1'b0;
        end else begin
            if (btn_sync1 == btn_stable) begin
                count <= 0;
            end else begin
                count <= count + 1;
                if (count >= DEBOUNCE_LIMIT) begin
                    btn_stable <= btn_sync1;
                    count      <= 0;
                end
            end
        end
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            btn_stable_d <= 1'b0;
            btn_pulse    <= 1'b0;
        end else begin
            btn_stable_d <= btn_stable;
            btn_pulse    <= btn_stable & ~btn_stable_d;
        end
    end
endmodule

module secure_memory #(
    parameter NUM_CANDIDATES = 4,
    parameter COUNT_WIDTH    = 8
)(
    input  wire clk,
    input  wire rst,
    input  wire write_en,
    input  wire [$clog2(NUM_CANDIDATES)-1:0] candidate_sel,
    input  wire lock,
    output reg  [COUNT_WIDTH-1:0] counts [0:NUM_CANDIDATES-1]
);
    integer i;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            for (i = 0; i < NUM_CANDIDATES; i = i + 1)
                counts[i] <= {COUNT_WIDTH{1'b0}};
        end else if (write_en && !lock) begin
            counts[candidate_sel] <= counts[candidate_sel] + 1'b1;
        end
    end
endmodule

module voting_machine #(
    parameter NUM_CANDIDATES = 4,
    parameter COUNT_WIDTH    = 8
)(
    input  wire clk,
    input  wire rst,
    input  wire auth_en,
    input  wire [NUM_CANDIDATES-1:0] cand_btn_raw,
    input  wire lock_in,
    output wire [1:0] state_led,
    output wire vote_accepted_pulse,
    output wire invalid_attempt_pulse,
    output wire [COUNT_WIDTH-1:0] count0,
    output wire [COUNT_WIDTH-1:0] count1,
    output wire [COUNT_WIDTH-1:0] count2,
    output wire [COUNT_WIDTH-1:0] count3
);
    localparam IDLE       = 2'b00;
    localparam AUTHORIZED = 2'b01;
    localparam VOTE_CAST  = 2'b10;
    localparam LOCKED     = 2'b11;

    reg [1:0] state, next_state;

    wire [NUM_CANDIDATES-1:0] cand_btn_clean;
    genvar g;
    generate
        for (g = 0; g < NUM_CANDIDATES; g = g + 1) begin : DEBOUNCERS
            debounce #(.DEBOUNCE_LIMIT(16)) u_debounce (
                .clk      (clk),
                .rst      (rst),
                .btn_in   (cand_btn_raw[g]),
                .btn_pulse(cand_btn_clean[g])
            );
        end
    endgenerate

    reg [$clog2(NUM_CANDIDATES)-1:0] cand_sel;
    reg any_press;
    integer j;
    always @(*) begin
        any_press = 1'b0;
        cand_sel  = {($clog2(NUM_CANDIDATES)){1'b0}};
        for (j = NUM_CANDIDATES-1; j >= 0; j = j - 1) begin
            if (cand_btn_clean[j]) begin
                any_press = 1'b1;
                cand_sel  = j[$clog2(NUM_CANDIDATES)-1:0];
            end
        end
    end

    always @(posedge clk or posedge rst) begin
        if (rst)
            state <= IDLE;
        else if (lock_in)
            state <= LOCKED;
        else
            state <= next_state;
    end

    always @(*) begin
        next_state = state;
        case (state)
            IDLE:       if (auth_en) next_state = AUTHORIZED;
            AUTHORIZED: if (any_press) next_state = VOTE_CAST;
            VOTE_CAST:  next_state = IDLE;
            LOCKED:     next_state = LOCKED;
            default:    next_state = IDLE;
        endcase
    end

    assign state_led = state;
    wire write_en = (state == AUTHORIZED) && any_press;
    assign vote_accepted_pulse   = (state == AUTHORIZED) && any_press && !lock_in;
    assign invalid_attempt_pulse = (state == IDLE) && any_press;

    wire [COUNT_WIDTH-1:0] counts_arr [0:NUM_CANDIDATES-1];

    secure_memory #(
        .NUM_CANDIDATES(NUM_CANDIDATES),
        .COUNT_WIDTH   (COUNT_WIDTH)
    ) u_secure_memory (
        .clk          (clk),
        .rst          (rst),
        .write_en     (write_en),
        .candidate_sel(cand_sel),
        .lock         (state == LOCKED),
        .counts       (counts_arr)
    );

    assign count0 = counts_arr[0];
    assign count1 = counts_arr[1];
    assign count2 = counts_arr[2];
    assign count3 = counts_arr[3];
endmodule
