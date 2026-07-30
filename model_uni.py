"""
UNIFIED minimal Cayley-tree model.

ONE universal cell everywhere (leaf, intermediate, root). Every cell has:
  memory (shift register) + state + C1 + C2 + start + ONE K-map block.

Differences are only tie-offs / a role bit -- NOT different logic:
  Leaf : children tied to 0 (l=r=0), start=1 at reset, s = own mem bit.
         adder present but carries stay 0 -> pure pass-through.
  Inter: l,r = child states, s = own mem bit, start propagates from children.
  Root : l,r,s = three child states, no operand memory; instead its memory
         is the RESULT shift register (sum bits shift IN). NO external
         collector (no index counter, comparator or mux).

K-map block (Total = l+r+s+C1+2*C2):
  state = l^r^s^C1
  C1    = MAJ(l,r,s) ^ (C1&(l^r^s)) ^ C2
  C2    = (l&r&s&C1) | (C2&MAJ) | (C1&C2&(l|r|s))
"""

W = 5           # operand memory width ("5 bit memory, not more than that")
RESW = 12       # root result-memory width
CYCLES = 2 + RESW   # root is active exactly RESW cycles (cycles 3..2+RESW)


def MAJ(a, b, c):
    return (a & b) | (b & c) | (a & c)


def compute(l, r, s, C1, C2):
    xrs = l ^ r ^ s
    state = xrs ^ C1
    c1 = MAJ(l, r, s) ^ (C1 & xrs) ^ C2
    c2 = (l & r & s & C1) | (C2 & MAJ(l, r, s)) | (C1 & C2 & (l | r | s))
    return state, c1, c2


class Node:
    """One universal cell. is_root picks result-shift vs data-shift memory."""
    def __init__(self, value=0, start0=0, is_root=False, memw=W):
        self.is_root = is_root
        self.memw = memw
        self.mem = [(value >> i) & 1 for i in range(memw)]  # mem[0] = LSB
        self.start = start0
        self.state = 0
        self.C1 = 0
        self.C2 = 0

    def next(self, l_state, r_state, s_state, l_st, r_st, s_st):
        nstart = self.start | l_st | r_st | s_st
        if self.start:
            s = s_state if self.is_root else self.mem[0]
            ns, nc1, nc2 = compute(l_state, r_state, s, self.C1, self.C2)
            if self.is_root:
                nmem = self.mem[1:] + [ns]           # shift down; ns enters at top
            else:
                nmem = self.mem[1:] + [0]            # shift out data (LSB first)
        else:
            ns, nc1, nc2 = 0, 0, 0
            nmem = self.mem
        return ns, nc1, nc2, nmem, nstart

    def commit(self, ns, nc1, nc2, nmem, nstart):
        self.state, self.C1, self.C2 = ns, nc1, nc2
        self.mem, self.start = nmem, nstart


def simulate(vals):
    # vals = [I1,I2,I3, L1..L6]
    inters = [Node(v, start0=0) for v in vals[0:3]]
    leaves = [Node(v, start0=1) for v in vals[3:9]]   # leaves start at reset
    root = Node(start0=0, is_root=True, memw=RESW)

    for _ in range(CYCLES):
        # compute phase -- everyone reads CURRENT registers
        lf_n = [lf.next(0, 0, 0, 0, 0, 0) for lf in leaves]  # leaves: no children
        in_n = [
            inters[0].next(leaves[0].state, leaves[1].state, 0,
                           leaves[0].start, leaves[1].start, 0),
            inters[1].next(leaves[2].state, leaves[3].state, 0,
                           leaves[2].start, leaves[3].start, 0),
            inters[2].next(leaves[4].state, leaves[5].state, 0,
                           leaves[4].start, leaves[5].start, 0),
        ]
        rt_n = root.next(inters[0].state, inters[1].state, inters[2].state,
                         inters[0].start, inters[1].start, inters[2].start)
        # commit phase -- all registers update together
        for lf, n in zip(leaves, lf_n):
            lf.commit(*n)
        for it, n in zip(inters, in_n):
            it.commit(*n)
        root.commit(*rt_n)

    # result lives in the root's own memory, bit i at position i
    return sum(b << i for i, b in enumerate(root.mem))


def run():
    tests = [
        ([3] * 9, 27),
        ([1, 2, 3, 4, 5, 6, 7, 8, 9], 45),
        ([0] * 9, 0),
        ([31] * 9, 279),
        ([1, 0, 0, 0, 0, 0, 0, 0, 0], 1),
        ([10, 20, 5, 7, 0, 31, 1, 2, 30], 106),
    ]
    allok = True
    for vals, exp in tests:
        got = simulate(vals)
        ok = got == exp
        allok &= ok
        print(f"{'PASS' if ok else 'FAIL'}  expected={exp:4d}  got={got:4d}  {vals}")
    print("ALL PASS" if allok else "SOME FAILED")


if __name__ == "__main__":
    run()
