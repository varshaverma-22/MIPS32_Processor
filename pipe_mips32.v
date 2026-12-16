`timescale 1ns/1ps
// Educational MIPS-style processor (custom opcodes, word-addressed memory).
// clk1 and clk2 must have alternating, non-overlapping rising edges.
// Load instructions/data into Mem from the simulation testbench.
module pipe_mips32(
    input wire clk1, clk2, reset,
    output reg HALTED
);
    localparam [5:0] ADD=6'h00, SUB=6'h01, AND_OP=6'h02,
        OR_OP=6'h03, SLT=6'h04, MUL=6'h05, LW=6'h08, SW=6'h09,
        ADDI=6'h0a, SUBI=6'h0b, SLTI=6'h0c, BNEQZ=6'h0d,
        BEQZ=6'h0e, HLT=6'h3f;
    localparam [2:0] RR_ALU=0, RM_ALU=1, LOAD=2, STORE=3,
        BRANCH=4, HALT=5;

    reg [31:0] PC;
    reg [31:0] Reg [0:31];
    reg [31:0] Mem [0:1023];

    // Pipeline registers and valid bits (0 = bubble).
    reg IF_ID_valid, ID_EX_valid, EX_MEM_valid, MEM_WB_valid;
    reg [31:0] IF_ID_IR, IF_ID_NPC;
    reg [31:0] ID_EX_IR, ID_EX_NPC, ID_EX_A, ID_EX_B, ID_EX_Imm;
    reg [2:0] ID_EX_type, EX_MEM_type, MEM_WB_type;
    reg [31:0] EX_MEM_IR, EX_MEM_ALUOut, EX_MEM_B;
    reg [31:0] MEM_WB_IR, MEM_WB_ALUOut, MEM_WB_LMD;
    reg stall, stop_fetch;

    wire [5:0] opcode = IF_ID_IR[31:26];
    wire [4:0] rs = IF_ID_IR[25:21];
    wire [4:0] rt = IF_ID_IR[20:16];
    reg [2:0] decoded_type;
    reg uses_rs, uses_rt;

    // Decode instruction and determine which source registers it reads.
    always @* begin
        decoded_type = HALT;
        uses_rs = 0;
        uses_rt = 0;
        case (opcode)
            ADD, SUB, AND_OP, OR_OP, SLT, MUL: begin
                decoded_type = RR_ALU; uses_rs = 1; uses_rt = 1;
            end
            ADDI, SUBI, SLTI: begin
                decoded_type = RM_ALU; uses_rs = 1;
            end
            LW: begin decoded_type = LOAD; uses_rs = 1; end
            SW: begin decoded_type = STORE; uses_rs = 1; uses_rt = 1; end
            BEQZ, BNEQZ: begin decoded_type = BRANCH; uses_rs = 1; end
            HLT: decoded_type = HALT;
            default: decoded_type = HALT; // Unsupported opcode stops execution.
        endcase
    end

    // Detect RAW dependencies against the instruction currently in EX/MEM.
    // MEM/WB writes back on clk1 before the next clk2 decode.
    wire ex_writes = EX_MEM_valid &&
        ((EX_MEM_type == RR_ALU) || (EX_MEM_type == RM_ALU) ||
         (EX_MEM_type == LOAD));
    wire [4:0] ex_dest = (EX_MEM_type == RR_ALU) ?
        EX_MEM_IR[15:11] : EX_MEM_IR[20:16];
    wire raw_hazard = ex_writes && (ex_dest != 0) &&
        ((uses_rs && rs == ex_dest) || (uses_rt && rt == ex_dest));

    // Branch decision available at the EX/FETCH clk1 edge.
    wire branch_taken = ID_EX_valid && (ID_EX_type == BRANCH) &&
        (((ID_EX_IR[31:26] == BEQZ) && (ID_EX_A == 0)) ||
         ((ID_EX_IR[31:26] == BNEQZ) && (ID_EX_A != 0)));
    wire [31:0] branch_target = ID_EX_NPC + ID_EX_Imm;
    wire halt_in_ex = ID_EX_valid && (ID_EX_type == HALT);

    // 1. IF: fetch, stall, redirect, or stop fetching.
    always @(posedge clk1 or posedge reset) begin
        if (reset) begin
            PC <= 0;
            IF_ID_IR <= 0;
            IF_ID_NPC <= 0;
            IF_ID_valid <= 0;
            stop_fetch <= 0;
        end else if (!HALTED) begin
            if (stop_fetch || halt_in_ex) begin
                IF_ID_valid <= 0;
                stop_fetch <= 1;
            end else if (branch_taken) begin
                IF_ID_IR <= Mem[branch_target];
                IF_ID_NPC <= branch_target + 1;
                PC <= branch_target + 1;
                IF_ID_valid <= 1;
            end else if (!stall) begin
                IF_ID_IR <= Mem[PC];
                IF_ID_NPC <= PC + 1;
                PC <= PC + 1;
                IF_ID_valid <= 1;
            end
            // A stall holds PC and IF/ID unchanged.
        end
    end

    // 2. ID: read operands; insert a bubble when a dependency is found.
    always @(posedge clk2 or posedge reset) begin
        if (reset) begin
            ID_EX_valid <= 0;
            ID_EX_IR <= 0; ID_EX_NPC <= 0;
            ID_EX_A <= 0; ID_EX_B <= 0; ID_EX_Imm <= 0;
            ID_EX_type <= HALT;
            stall <= 0;
        end else if (!HALTED) begin
            stall <= 0;
            ID_EX_valid <= 0;
            if (IF_ID_valid) begin
                if (raw_hazard) begin
                    stall <= 1;
                end else begin
                    ID_EX_valid <= 1;
                    ID_EX_IR <= IF_ID_IR;
                    ID_EX_NPC <= IF_ID_NPC;
                    ID_EX_A <= (rs == 0) ? 32'd0 : Reg[rs];
                    ID_EX_B <= (rt == 0) ? 32'd0 : Reg[rt];
                    ID_EX_Imm <= {{16{IF_ID_IR[15]}}, IF_ID_IR[15:0]};
                    ID_EX_type <= decoded_type;
                end
            end
        end
    end

    // 3. EX: ALU, effective address and branch target.
    always @(posedge clk1 or posedge reset) begin
        if (reset) begin
            EX_MEM_valid <= 0; EX_MEM_type <= HALT;
            EX_MEM_IR <= 0; EX_MEM_ALUOut <= 0; EX_MEM_B <= 0;
        end else if (!HALTED) begin
            EX_MEM_valid <= ID_EX_valid;
            EX_MEM_type <= ID_EX_type;
            EX_MEM_IR <= ID_EX_IR;
            EX_MEM_B <= ID_EX_B;
            EX_MEM_ALUOut <= 0;
            if (ID_EX_valid) begin
                case (ID_EX_type)
                    RR_ALU: case (ID_EX_IR[31:26])
                        ADD: EX_MEM_ALUOut <= ID_EX_A + ID_EX_B;
                        SUB: EX_MEM_ALUOut <= ID_EX_A - ID_EX_B;
                        AND_OP: EX_MEM_ALUOut <= ID_EX_A & ID_EX_B;
                        OR_OP: EX_MEM_ALUOut <= ID_EX_A | ID_EX_B;
                        SLT: EX_MEM_ALUOut <= ($signed(ID_EX_A) < $signed(ID_EX_B));
                        MUL: EX_MEM_ALUOut <= ID_EX_A * ID_EX_B;
                        default: EX_MEM_ALUOut <= 0;
                    endcase
                    RM_ALU: case (ID_EX_IR[31:26])
                        ADDI: EX_MEM_ALUOut <= ID_EX_A + ID_EX_Imm;
                        SUBI: EX_MEM_ALUOut <= ID_EX_A - ID_EX_Imm;
                        SLTI: EX_MEM_ALUOut <= ($signed(ID_EX_A) < $signed(ID_EX_Imm));
                        default: EX_MEM_ALUOut <= 0;
                    endcase
                    LOAD, STORE: EX_MEM_ALUOut <= ID_EX_A + ID_EX_Imm;
                    BRANCH: EX_MEM_ALUOut <= branch_target;
                    default: EX_MEM_ALUOut <= 0;
                endcase
            end
        end
    end

    // 4. MEM: access unified memory or pass the result forward.
    always @(posedge clk2 or posedge reset) begin
        if (reset) begin
            MEM_WB_valid <= 0; MEM_WB_type <= HALT;
            MEM_WB_IR <= 0; MEM_WB_ALUOut <= 0; MEM_WB_LMD <= 0;
        end else if (!HALTED) begin
            MEM_WB_valid <= EX_MEM_valid;
            MEM_WB_type <= EX_MEM_type;
            MEM_WB_IR <= EX_MEM_IR;
            MEM_WB_ALUOut <= EX_MEM_ALUOut;
            MEM_WB_LMD <= 0;
            if (EX_MEM_valid) begin
                case (EX_MEM_type)
                    LOAD: MEM_WB_LMD <= Mem[EX_MEM_ALUOut];
                    STORE: Mem[EX_MEM_ALUOut] <= EX_MEM_B;
                    default: ;
                endcase
            end
        end
    end

    // 5. WB: commit results, preserve register zero and stop on HLT.
    integer k;
    always @(posedge clk1 or posedge reset) begin
        if (reset) begin
            HALTED <= 0;
            for (k=0; k<32; k=k+1) Reg[k] <= 0;
        end else if (!HALTED && MEM_WB_valid) begin
            case (MEM_WB_type)
                RR_ALU: if (MEM_WB_IR[15:11] != 0)
                    Reg[MEM_WB_IR[15:11]] <= MEM_WB_ALUOut;
                RM_ALU: if (MEM_WB_IR[20:16] != 0)
                    Reg[MEM_WB_IR[20:16]] <= MEM_WB_ALUOut;
                LOAD: if (MEM_WB_IR[20:16] != 0)
                    Reg[MEM_WB_IR[20:16]] <= MEM_WB_LMD;
                HALT: HALTED <= 1;
                default: ;
            endcase
        end
    end
endmodule
