
# ⚙️ 5-Stage Pipelined MIPS32 Processor in Verilog

This repository contains a Verilog HDL implementation of a **32-bit MIPS32 Processor** utilizing a **5-stage pipeline architecture** with a non-overlapping two-phase clocking scheme (`clk1` and `clk2`).

---

## 📌 Features & Supported Instructions

* **Architecture:** 32-bit RISC design with a 5-stage pipeline (`IF` ➔ `ID` ➔ `EX` ➔ `MEM` ➔ `WB`).
* **Clock Scheme:** Dual-phase non-overlapping clock system (`clk1` and `clk2`) to separate pipeline stage register transfers cleanly.
* **Storage Elements:**
  * **Register File:** $32 \times 32$-bit register bank (`Reg[0:31]`).
  * **Memory:** $1024 \times 32$-bit single word-addressable data/instruction memory (`Mem[0:1023]`).
* **Supported Instruction Set:**
  * **R-Type (RR_ALU):** `ADD`, `SUB`, `AND`, `OR`, `SLT`, `MUL`
  * **I-Type (RM_ALU):** `ADDI`, `SUBI`, `SLTI`
  * **Memory Operations:** `LW` (Load Word), `SW` (Store Word)
  * **Branch Operations:** `BEQZ` (Branch if Equal Zero), `BNEQZ` (Branch if Not Equal Zero)
  * **Control:** `HLT` (Halt Execution)

---

## 🏗️ 5-Stage Pipeline Breakdown

1. **`IF` (Instruction Fetch - `clk1`):** Fetches instructions from memory pointed to by `PC` and handles branch target update.
2. **`ID` (Instruction Decode - `clk2`):** Reads register operands ($rs, rt$), sign-extends 16-bit immediate values, and decodes instruction types.
3. **`EX` (Execute - `clk1`):** Performs ALU computations, computes memory target addresses, and evaluates branch conditions.
4. **`MEM` (Memory Access - `clk2`):** Reads from or writes to data memory (`Mem`) for load/store operations.
5. **`WB` (Write Back - `clk1`):** Writes execution or memory results back into the target destination register.

---

## 📂 Repository Structure

```text
.
├── mips_pipe.v        # Core 5-stage pipelined MIPS32 processor module
├── mips_pipe_tb1.v    # Testbench 1: Arithmetic & Register File Operations
├── mips_pipe_tb2.v    # Testbench 2: Memory Access (LW / SW) Operations
└── README.md          # Documentation
