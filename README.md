# 8-bit_CPU
Custom 8-bit CPU with memory-mapped UART. Instruction Set Architecture utilizes two-byte jump instructions, allowing for access of all 256 lines of instruction memory. Data memory is useful for operations. Both data memory and register file are currently used to store constants; adding a MOV operation will make register file more useful.
# Information #
Specifics of the CPU, such as the memory map and instruction set architecture, can be found in './docs/cpu_report.pdf'.
