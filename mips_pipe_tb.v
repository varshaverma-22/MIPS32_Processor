`timescale 1ns/1ps
module mips_pipe_tb;
    reg clk1=0, clk2=0, reset=1;
    wire HALTED;
    pipe_mips32 dut(.clk1(clk1), .clk2(clk2), .reset(reset), .HALTED(HALTED));

    // Same two-phase clock scheme as the original project.
    always begin
        #5 clk1=1; #5 clk1=0;
        #5 clk2=1; #5 clk2=0;
    end

    // Encode the original project's custom instruction formats.
    function [31:0] rr;
        input [5:0] op;
        input [4:0] rs, rt, rd;
        begin rr = {op, rs, rt, rd, 11'b0}; end
    endfunction
    function [31:0] imm;
        input [5:0] op;
        input [4:0] rs, rt;
        input [15:0] val;
        begin imm = {op, rs, rt, val}; end
    endfunction

    integer i, errors, stalls;
    reg [31:0] final_pc;
    task check;
        input [31:0] actual, expected;
        input [8*40-1:0] label_text;
        begin
            if (actual !== expected) begin
                $display("FAIL %0s: got %h, expected %h",label_text,actual,expected);
                errors=errors+1;
            end else $display("PASS %0s = %h (%0d)",label_text,actual,$signed(actual));
        end
    endtask

    always @(posedge clk1)
        if (!reset && !HALTED && dut.stall) stalls=stalls+1;

    initial begin
        errors=0; stalls=0;
        // Fill unused locations with HLT; reset does not erase program memory.
        for (i=0;i<1024;i=i+1) dut.Mem[i]=32'hfc000000;
        dut.Mem[0]  = imm(6'h0a,0,1,10);       // ADDI R1,R0,10
        dut.Mem[1]  = imm(6'h0a,0,2,20);       // ADDI R2,R0,20
        dut.Mem[2]  = rr (6'h00,1,2,4);        // ADD  R4,R1,R2 (RAW)
        dut.Mem[3]  = imm(6'h0a,0,3,25);       // ADDI R3,R0,25
        dut.Mem[4]  = rr (6'h00,4,3,5);        // ADD  R5,R4,R3 (RAW)
        dut.Mem[5]  = rr (6'h01,5,1,6);        // SUB  R6,R5,R1
        dut.Mem[6]  = rr (6'h02,1,2,7);        // AND  R7,R1,R2 = 0
        dut.Mem[7]  = rr (6'h03,1,2,8);        // OR   R8,R1,R2 = 30
        dut.Mem[8]  = rr (6'h05,1,2,9);        // MUL  R9,R1,R2 = 200
        dut.Mem[9]  = imm(6'h0a,0,10,-16'sd5); // ADDI R10,R0,-5
        dut.Mem[10] = rr (6'h04,10,1,11);      // SLT  R11,R10,R1
        dut.Mem[11] = imm(6'h0c,10,12,-16'sd6);// SLTI R12,R10,-6
        dut.Mem[12] = imm(6'h0b,1,13,3);       // SUBI R13,R1,3
        dut.Mem[13] = imm(6'h0a,0,14,120);     // ADDI R14,R0,120
        dut.Mem[14] = imm(6'h08,14,15,0);      // LW   R15,0(R14)
        dut.Mem[15] = imm(6'h0a,15,15,45);     // ADDI R15,R15,45 (load-use)
        dut.Mem[16] = imm(6'h09,14,15,1);      // SW   R15,1(R14)
        dut.Mem[17] = imm(6'h0e,7,0,1);        // BEQZ R7,+1 taken
        dut.Mem[18] = 32'hfc000000;           // Wrong-path HLT: must skip
        dut.Mem[19] = imm(6'h0d,1,0,1);        // BNEQZ R1,+1 taken
        dut.Mem[20] = imm(6'h09,14,1,2);       // Wrong-path store: must skip
        dut.Mem[21] = imm(6'h0e,1,0,1);        // BEQZ R1,+1 not taken
        dut.Mem[22] = imm(6'h0a,0,16,77);      // ADDI R16,R0,77
        dut.Mem[23] = imm(6'h0d,7,0,1);        // BNEQZ R7,+1 not taken
        dut.Mem[24] = imm(6'h0a,0,17,88);      // ADDI R17,R0,88
        dut.Mem[25] = imm(6'h0a,0,0,99);       // Attempt to write R0
        dut.Mem[26] = imm(6'h0a,0,18,3);       // R18 must equal 3
        dut.Mem[27] = 32'hfc000000;           // HLT
        dut.Mem[28] = imm(6'h09,14,1,2);       // After halt: must not execute
        dut.Mem[120]=85;
        dut.Mem[121]=0;
        dut.Mem[122]=1234;

        #21 reset=0;
        // Bounded wait so a broken CPU cannot hang the simulation forever.
        for (i=0; i<200 && HALTED!==1'b1; i=i+1) begin
            @(negedge clk2);
        end
        #1;
        check({31'b0,HALTED},1,"HALTED");
        final_pc=dut.PC;
        #80;
        check(dut.PC,final_pc,"PC stable after halt");
        check(dut.Reg[0],0,"R0 remains zero");
        check(dut.Reg[1],10,"R1 ADDI");
        check(dut.Reg[2],20,"R2 ADDI");
        check(dut.Reg[3],25,"R3 ADDI");
        check(dut.Reg[4],30,"R4 ADD");
        check(dut.Reg[5],55,"R5 ADD dependency");
        check(dut.Reg[6],45,"R6 SUB");
        check(dut.Reg[7],0,"R7 AND");
        check(dut.Reg[8],30,"R8 OR");
        check(dut.Reg[9],200,"R9 MUL");
        check(dut.Reg[10],32'hfffffffb,"R10 sign extension");
        check(dut.Reg[11],1,"R11 signed SLT");
        check(dut.Reg[12],0,"R12 signed SLTI");
        check(dut.Reg[13],7,"R13 SUBI");
        check(dut.Reg[14],120,"R14 address");
        check(dut.Reg[15],130,"R15 LW then ADDI");
        check(dut.Reg[16],77,"R16 BEQZ not taken");
        check(dut.Reg[17],88,"R17 BNEQZ not taken");
        check(dut.Reg[18],3,"R18 reads zero");
        check(dut.Mem[120],85,"Mem[120] original");
        check(dut.Mem[121],130,"Mem[121] SW");
        check(dut.Mem[122],1234,"No wrong-path or post-halt store");
        $display("RAW stall cycles: %0d",stalls);
        if (stalls==0) errors=errors+1;
        // Verify reset can restart and clear register/pipeline state.
        reset=1; #1;
        check({31'b0,HALTED},0,"Reset clears halt");
        check(dut.PC,0,"Reset clears PC");
        check(dut.Reg[15],0,"Reset clears register");
        check({31'b0,dut.ID_EX_valid},0,"Reset clears pipeline valid");
        if (errors==0) $display("ALL TESTS PASSED");
        else $display("TESTS FAILED: %0d errors",errors);
        $finish;
    end
endmodule
