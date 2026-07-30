//============================================================
//  tb_cayley_sum.v  -  testbench for the unified cayley_sum (node.v)
//
//  Result lives in the ROOT's own memory, so run exactly
//  CYCLES = 2 + RESW clocks after reset, then compare `result`.
//
//  Order of run_vector args: (i1v,i2v,i3v, l1..l6, expected_sum)
//
//  Run (Icarus):  iverilog -o sim tb_cayley_sum.v cayley_sum.v node.v
//                 vvp sim
//  Run (ModelSim): vlog node.v cayley_sum.v tb_cayley_sum.v ; \
//                  vsim -c tb_cayley_sum -do "run -all; quit"
//============================================================
`timescale 1ns/1ps
module tb_cayley_sum;
    localparam W      = 5;
    localparam RESW   = 12;
    localparam CYCLES = 2 + RESW;   // root active exactly RESW cycles

    reg  clk = 1'b0, rst;
    reg  [W-1:0] l1,l2,l3,l4,l5,l6, i1v,i2v,i3v;
    wire [RESW-1:0] result;
    wire root_active;
    integer errors = 0;

    cayley_sum #(.W(W), .RESW(RESW)) DUT (
        .clk(clk), .rst(rst),
        .l1(l1), .l2(l2), .l3(l3), .l4(l4), .l5(l5), .l6(l6),
        .i1v(i1v), .i2v(i2v), .i3v(i3v),
        .result(result), .root_active(root_active)
    );

    always #5 clk = ~clk;   // 100 MHz

    task run_vector;
        input [W-1:0] a1,a2,a3, b1,b2,b3,b4,b5,b6;
        input [RESW-1:0] expected;
        integer k;
        begin
            i1v=a1; i2v=a2; i3v=a3;
            l1=b1; l2=b2; l3=b3; l4=b4; l5=b5; l6=b6;
            rst = 1'b1; @(posedge clk); #1;   // load operands
            rst = 1'b0;
            for (k=0; k<CYCLES; k=k+1) begin @(posedge clk); #1; end
            if (result === expected)
                $display("PASS  expected=%0d  got=%0d", expected, result);
            else begin
                $display("FAIL  expected=%0d  got=%0d", expected, result);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        //          i1 i2 i3   l1 l2 l3 l4 l5 l6    expected
        run_vector( 3, 3, 3,   3, 3, 3, 3, 3, 3,        27);
        run_vector( 1, 2, 3,   4, 5, 6, 7, 8, 9,        45);
        run_vector( 0, 0, 0,   0, 0, 0, 0, 0, 0,         0);
        run_vector(31,31,31,  31,31,31,31,31,31,       279);
        run_vector( 1, 0, 0,   0, 0, 0, 0, 0, 0,         1);
        run_vector(10,20, 5,   7, 0,31, 1, 2,30,       106);

        if (errors == 0) $display("ALL PASS");
        else             $display("SOME FAILED (%0d)", errors);
        $finish;
    end
endmodule
