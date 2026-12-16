# 32-bit Five-Stage Pipelined MIPS-Style Processor

An educational 32-bit processor implemented in Verilog HDL with a five-stage pipeline, automatic read-after-write (RAW) hazard detection, stalling, and conditional branch redirection. Functionally verified in AMD Xilinx Vivado XSim.

## Architecture

```mermaid
flowchart LR
    PC[Program counter] --> IF[IF: Fetch]
    IF --> A[IF/ID]
    A --> ID[ID: Decode]
    ID --> B[ID/EX]
    B --> EX[EX: Execute]
    EX --> C[EX/MEM]
    C --> MEM[MEM: Access]
    MEM --> D[MEM/WB]
    D --> WB[WB: Write back]
    RF[Register bank] --> ID
    WB --> RF
    EX -->|Taken branch target| IF
    H[RAW hazard detection] -->|Hold PC and IF/ID| IF
    H -->|Insert bubble| ID
    C --> H
    A --> H
```

The IF, EX and WB stages update on clk1. ID and MEM update on clk2. The clock phases alternate, with non-overlapping high intervals. The instruction and data memory is a unified 1,024-word array.

## Key specifications

| Parameter | Implementation |
|---|---|
| Data and instruction width | 32 bits |
| Pipeline stages | IF, ID, EX, MEM, WB |
| Register bank | 32 × 32 bits; R0 remains zero |
| Unified memory | 1,024 × 32 bits (4 KiB) |
| Addressing | Word-addressed; PC increments by one |
| Instruction encoding | Custom MIPS-style subset, not binary-compatible MIPS32 |
| Hazard handling | RAW interlock with bubble insertion; no forwarding |
| Branch handling | BEQZ/BNEQZ target redirection |
| Reset | Active-high asynchronous reset of processor state |
| Verification | Self-checking Verilog testbench |

## Supported instructions

| Category | Instructions |
|---|---|
| Arithmetic | ADD, SUB, MUL |
| Logic | AND, OR |
| Signed comparison | SLT, SLTI |
| Immediate | ADDI, SUBI |
| Memory | LW, SW |
| Conditional branch | BEQZ, BNEQZ |
| Control | HLT |

For register-register operations, the fields are opcode [31:26], rs [25:21], rt [20:16], rd [15:11], and 11 unused bits. Immediate instructions use opcode, rs, rt and a 16-bit sign-extended immediate. Load/store and branch addresses are word addresses.

## RAW hazard handling

When the instruction in IF/ID reads a register that a valid instruction in EX/MEM will write, the decoder raises stall and marks ID/EX invalid. On the next clk1 edge, the fetch stage holds PC and IF/ID, while the older instruction can write back. The dependent instruction is decoded again after its operand is ready. A valid bit distinguishes a real instruction from a pipeline bubble.

![Zoomed RAW hazard waveform](results/hazard_detection.png)

At approximately 300 ns, the waveform shows raw_hazard=1, stall=1, ID_EX_valid=0 and PC=11. The pending signed SLT reads R10, which is being updated by the preceding ADDI.

## Functional verification

The testbench loads a program directly into the unified memory and automatically checks the resulting register and memory values. The recorded Vivado run exercised all 14 implemented instruction kinds, with 28 passing checks, zero failed checks and 7 counted stall cycles. The testbench finished at 802 ns (including reset and post-halt verification; not a hardware performance measurement).

| Check | Observed result |
|---|---:|
| ADD R4, R1, R2 | 30 |
| Dependent ADD R5, R4, R3 | 55 |
| SUB | 45 |
| AND / OR | 0 / 30 |
| MUL | 200 |
| Signed immediate | -5 |
| SLT / SLTI | 1 / 0 |
| LW then ADDI then SW | Mem[121] = 130 |
| Wrong-path / post-halt store blocked | Mem[122] remains 1234 |
| Reset and R0 protection | PASS |

![Self-checking console results](results/console_pass.png)

![Complete processor waveform](results/processor_waveform.png)

![Load-use stalls and taken branches](results/load_use_branch.png)

The full waveform shows the count reaching seven stalls, taken branches redirecting fetch, and HALTED asserted before the final reset. After reset the PC and register state return to zero.

## Repository layout

```text
MIPS32_Pipelined_Processor/
├── README.md
├── rtl/pipe_mips32.v
├── tb/mips_pipe_tb.v
├── results/
│   ├── console_pass.png
│   ├── processor_waveform.png
│   ├── hazard_detection.png
│   └── load_use_branch.png
└── docs/ (report in Word and PDF)
```

## Run in Vivado

1. Create an RTL project. No board configuration is required for behavioral simulation.
2. Add the Verilog file under rtl as a Design Source.
3. Add the Verilog testbench under tb as a Simulation Source.
4. Select mips_pipe_tb as the simulation top.
5. Run Behavioral Simulation, then select Run All or enter `run all` in the simulator Tcl Console.
6. Inspect the final console result and internal signals (PC, raw_hazard, stall, ID_EX_valid, branch_taken, ALU results and HALTED).

Expected final message: `ALL TESTS PASSED`. The supplied evidence records a successful Vivado run; the included sources are the same design and test program in compact formatting.

## Scope and limitations

- This is an educational custom-encoded MIPS-style processor, not a full MIPS32 ISA implementation.
- No forwarding, cache, branch predictor, exceptions, interrupts or out-of-range address handling.
- Program and data initialization use testbench access to internal memory.
- Behavioral functional simulation is verified. No FPGA implementation, synthesis timing, power or area results are claimed.
- The included tests exercise the supported instructions and selected corner cases; they do not constitute exhaustive verification.

## Tools

Verilog HDL, AMD Xilinx Vivado, XSim, RTL design and waveform-based functional verification.
