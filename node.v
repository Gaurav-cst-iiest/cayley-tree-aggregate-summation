// ============================================================================
//  node.v  --  ONE universal Cayley-tree cell (leaf = intermediate = root)
// ----------------------------------------------------------------------------
//  Every node in the tree is THIS cell. There is no separate leaf logic and
//  no glue logic outside the nodes. A node only ever differs by tie-offs and
//  two parameters -- never by different gates:
//
//    Leaf         : START0=1, IS_ROOT=0, children tied to 0.
//                   Adder present but l=r=0 -> it just streams its own memory
//                   (carries stay 0). Self-terminates (shifts in 0).
//    Intermediate : START0=0, IS_ROOT=0, l/r = child states, s = own mem bit.
//    Root         : START0=0, IS_ROOT=1, l/r/s = the three child states.
//                   Its memory is the RESULT register: sum bits shift IN.
//
//  Exactly four flags: state, C1, C2, start.  ONE K-map block:
//    Total = l + r + s + C1 + 2*C2      (0..6)
//      state = l ^ r ^ s ^ C1
//      C1    = MAJ(l,r,s) ^ (C1 & (l^r^s)) ^ C2
//      C2    = (l&r&s&C1) | (C2 & MAJ) | (C1 & C2 & (l|r|s))
//      MAJ(a,b,c) = (a&b)|(b&c)|(a&c)
//
//  `start` is the only control: it ripples up one tree level per clock
//  (start_out = start | child starts). Fully synchronous: read neighbours'
//  CURRENT registers, commit next edge. Matches model_uni.py exactly.
// ============================================================================
module node #(
    parameter MEMW    = 5,   // memory width (W for operands, RESW for root)
    parameter IS_ROOT = 0,   // 1 = root (memory collects the result)
    parameter START0  = 0    // 1 = active from reset (leaves)
)(
    input  wire            clk,
    input  wire            rst,
    input  wire [MEMW-1:0] init_data,   // operand value (root: 0)

    input  wire            l_in,        // left  child state
    input  wire            r_in,        // right child state
    input  wire            s_in,        // root: third child state (else tie 0)
    input  wire            l_start,     // child start flags (else tie 0)
    input  wire            r_start,
    input  wire            s_start,

    output wire            state,       // sum bit to parent
    output wire            start_out,   // this node's start (parent observes it)
    output wire [MEMW-1:0] mem_out      // root: the accumulated result word
);

    reg [MEMW-1:0] mem;
    reg            start;
    reg            st, c1, c2;

    assign state     = st;
    assign start_out = start;
    assign mem_out   = mem;

    // own data bit: memory LSB for operand nodes, third child for the root
    wire s = IS_ROOT ? s_in : mem[0];

    // ---- the ONE K-map block (same gates in every node) ----------------
    wire xrs = l_in ^ r_in ^ s;
    wire maj = (l_in & r_in) | (r_in & s) | (l_in & s);
    wire orv =  l_in | r_in | s;

    wire ns  = xrs ^ c1;
    wire nc1 = maj ^ (c1 & xrs) ^ c2;
    wire nc2 = (l_in & r_in & s & c1) | (c2 & maj) | (c1 & c2 & orv);

    // activation ripples up one level per clock
    wire nstart = start | l_start | r_start | s_start;

    always @(posedge clk) begin
        if (rst) begin
            mem   <= init_data;
            start <= START0[0];
            st    <= 1'b0;
            c1    <= 1'b0;
            c2    <= 1'b0;
        end else begin
            start <= nstart;
            if (start) begin
                st <= ns;
                c1 <= nc1;
                c2 <= nc2;
                if (IS_ROOT)
                    mem <= {ns, mem[MEMW-1:1]};      // shift result bit IN
                else
                    mem <= {1'b0, mem[MEMW-1:1]};    // stream operand out, feed 0
            end else begin
                st <= 1'b0;
                c1 <= 1'b0;
                c2 <= 1'b0;
            end
        end
    end

endmodule
