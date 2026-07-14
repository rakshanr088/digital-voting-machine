`timescale 1ns/1ps

module tb_voting_machine;
    reg clk, rst, auth_en, lock_in;
    reg [3:0] cand_btn_raw;
    wire [1:0] state_led;
    wire vote_accepted_pulse, invalid_attempt_pulse;
    wire [7:0] count0, count1, count2, count3;

    voting_machine #(.NUM_CANDIDATES(4), .COUNT_WIDTH(8)) DUT (
        .clk(clk), .rst(rst), .auth_en(auth_en),
        .cand_btn_raw(cand_btn_raw), .lock_in(lock_in),
        .state_led(state_led),
        .vote_accepted_pulse(vote_accepted_pulse),
        .invalid_attempt_pulse(invalid_attempt_pulse),
        .count0(count0), .count1(count1), .count2(count2), .count3(count3)
    );

    always #5 clk = ~clk;

    task cast_vote(input [1:0] cand_idx);
        begin
            @(posedge clk); auth_en = 1'b1;
            @(posedge clk); auth_en = 1'b0;
            cand_btn_raw = (4'b0001 << cand_idx);
            repeat (20) @(posedge clk);
            cand_btn_raw = 4'b0000;
            repeat (20) @(posedge clk);   // full release settle time
        end
    endtask

    task press_without_auth(input [1:0] cand_idx);
        begin
            cand_btn_raw = (4'b0001 << cand_idx);
            repeat (20) @(posedge clk);
            cand_btn_raw = 4'b0000;
            repeat (20) @(posedge clk);   // full release settle time
        end
    endtask

    initial begin
        $dumpfile("voting_machine.vcd");
        $dumpvars(0, tb_voting_machine);

        clk = 0; rst = 1; auth_en = 0; cand_btn_raw = 4'b0000; lock_in = 0;
        repeat (3) @(posedge clk);
        rst = 0;

        $display("TEST 1: Valid votes");
        cast_vote(0); cast_vote(1); cast_vote(0); cast_vote(2); cast_vote(0);
        $display("Counts -> c0=%0d c1=%0d c2=%0d c3=%0d", count0, count1, count2, count3);
        if (count0==3 && count1==1 && count2==1 && count3==0)
            $display("PASS: valid vote counting correct");
        else $display("FAIL: valid vote counting incorrect");

        $display("TEST 2: Press without auth");
        press_without_auth(3);
        if (count3 == 0) $display("PASS: unauthenticated press ignored");
        else $display("FAIL: unauthenticated press counted");

        $display("TEST 3: Double-press after single auth");
        @(posedge clk); auth_en = 1'b1;
        @(posedge clk); auth_en = 1'b0;
        cand_btn_raw = 4'b1000;
        repeat (20) @(posedge clk);
        cand_btn_raw = 4'b0000;
        repeat (20) @(posedge clk);       // full release settle time
        cand_btn_raw = 4'b1000;
        repeat (20) @(posedge clk);
        cand_btn_raw = 4'b0000;
        repeat (20) @(posedge clk);       // full release settle time
        if (count3 == 1) $display("PASS: double vote blocked");
        else $display("FAIL: double vote not blocked (count3=%0d)", count3);

        $display("TEST 4: Lock then attempt vote");
        lock_in = 1'b1;
        @(posedge clk);
        lock_in = 1'b0;
        repeat (2) @(posedge clk);
        cast_vote(1);
        if (count1 == 1) $display("PASS: memory sealed after lock");
        else $display("FAIL: vote recorded after lock!");

        $display("FINAL TALLY: c0=%0d c1=%0d c2=%0d c3=%0d", count0, count1, count2, count3);
        repeat (5) @(posedge clk);
        $finish;
    end
endmodule