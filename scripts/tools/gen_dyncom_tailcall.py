#!/usr/bin/env python3
"""Generates a direct-threaded, register-pinned tail-call version of the dyncom interpreter
(arm_dyncom_interpreter_tc.inc).

Hot interpreter state lives in preserve_none registers:
  (cpu, inst_base, remaining, cache_base, tc_pages, tc_pc)
Each arm_inst stores its own direct TcHandler pointer (tc_fn) at offset 0 so straight-line
dispatch is a single load + indirect tail jump with zero ADRP, zero table lookup, zero
NumInstrsToExecute reload, and zero Reg[15] store-to-load chain across specialized handlers.

usage: gen_dyncom_tailcall.py <azahar src/core/arm> <output .inc>
"""
import re, sys

arm, out = sys.argv[1], sys.argv[2]
interp = open(f"{arm}/dyncom/arm_dyncom_interpreter.cpp").read().split("\n")
vfp = open(f"{arm}/skyeye_common/vfp/vfpinstr.cpp").read().split("\n")

LABEL = re.compile(r"^([A-Z][A-Z0-9_]*)\s*:\s*(?:/\*.*\*/\s*)?(\{)?\s*$")


def strip_code(line):
    """Line without // comments, string and char literals (for brace counting)."""
    s = re.sub(r'"(\\.|[^"\\])*"', '""', line)
    s = re.sub(r"'(\\.|[^'\\])*'", "''", s)
    return s.split("//")[0]


def parse(lines, start, stop):
    """[(labels, body_lines)] for label blocks in lines[start:stop]."""
    groups, pending, i = [], [], start
    while i < stop:
        m = LABEL.match(lines[i])
        if not m:
            i += 1
            continue
        pending.append(m.group(1))
        if not m.group(2):
            if i + 1 < stop and lines[i + 1].strip() == "{":  # brace on the next line
                i += 1
            else:  # alias label: the block follows
                i += 1
                continue
        depth, body, j = 1, [], i + 1
        while j < stop:
            code = strip_code(lines[j])
            depth += code.count("{") - code.count("}")
            if depth == 0:
                break
            body.append(lines[j])
            j += 1
        assert depth == 0, f"unbalanced block at {pending}"
        groups.append((pending, body))
        pending, i = [], j + 1
    assert not pending, pending
    return groups


d = next(n for n, l in enumerate(interp) if l.startswith("DISPATCH: {"))
v = next(n for n, l in enumerate(interp) if l.startswith("#define VFP_INTERPRETER_IMPL"))
e = next(n for n, l in enumerate(interp) if l.startswith("END: {"))
groups = parse(interp, d, v)
vfp_groups = []
k = 0
while k < len(vfp):
    if vfp[k].startswith("#ifdef VFP_INTERPRETER_IMPL"):
        depth, end = 0, k
        for n in range(k, len(vfp)):
            if vfp[n].lstrip().startswith("#if"):
                depth += 1
            elif vfp[n].lstrip().startswith("#endif"):
                depth -= 1
                if depth == 0:
                    end = n
                    break
        vfp_groups += parse(vfp, k + 1, end)
        k = end
    k += 1
tail = parse(interp, e, len(interp) - 1)  # END, INIT_INST_LENGTH (the function's final } excluded)
all_groups = groups + vfp_groups + tail

# Label order of the InstLabel table.
t0 = next(n for n, l in enumerate(interp) if "InstLabel[] = {" in l)
order = []
for l in interp[t0:]:
    order += re.findall(r"&&([A-Z0-9_]+)", l)
    if "};" in l:
        break
fn_of = {}
for labels, _ in all_groups:
    for lab in labels:
        fn_of[lab] = "TC_" + labels[-1]
missing = [l for l in order if l not in fn_of]
assert not missing, missing

# Specialized straight-line handlers proven by SpecializeArmInstruction to never read/write R15.
PC_CLEAN_BASES = {
    "ADD_IMM", "ADD_REG", "SUB_IMM", "SUB_REG",
    "ADD_IMM_NS", "ADD_REG_NS", "SUB_IMM_NS", "SUB_REG_NS",
    "ADD_SH_NS", "SUB_SH_NS", "RSB_IMM_NS",
    "CMP_IMM", "CMP_REG", "MOV_IMM", "MOV_REG",
    "LDR_IMM", "LDR_LIT", "STR_IMM", "LDRB_IMM", "STRB_IMM",
    "LDRH_IMM", "STRH_IMM", "LDRSH_IMM", "LDRSB_IMM",
    "ADD_SH", "SUB_SH", "CMP_SH", "MOV_SH", "ORR_SH",
    "AND_IMM", "AND_REG", "ORR_IMM", "ORR_REG",
    "EOR_IMM", "EOR_REG", "BIC_IMM", "BIC_REG",
    "MVN_IMM", "MVN_REG", "TST_IMM", "TST_REG",
    "RSB_IMM", "MUL_NS", "MLA_NS",
    "UXTB_FAST", "UXTH_FAST", "SXTB_FAST", "SXTH_FAST",
    "LDR_REG", "STR_REG", "LDRB_REG",
    "LDR_POST", "STR_POST", "LDRB_POST", "STRB_POST",
    "LDR_PREW", "STR_PREW", "LDRB_PREW", "STRB_PREW",
}
PC_CLEAN_HANDLERS = set()
for base in PC_CLEAN_BASES:
    PC_CLEAN_HANDLERS.add(f"{base}_INST")
    PC_CLEAN_HANDLERS.add(f"{base}_AL_INST")

PC_BRANCH_HANDLERS = {
    "BBL_INST", "B_AL_INST", "BL_AL_INST", "B_COND_INST",
    "CMP_IMM_B_COND_INST", "CMP_REG_B_COND_INST", "SUBS_IMM_B_COND_INST",
    "TST_IMM_B_COND_INST",
}


def rewrite_mem(line):
    line = line.replace("cpu->ReadMemory32(", "cpu->ReadMemory32WithPages(tc_pages, ")
    line = line.replace("cpu->WriteMemory32(", "cpu->WriteMemory32WithPages(tc_pages, ")
    line = line.replace("cpu->ReadMemory16(", "cpu->ReadMemory16WithPages(tc_pages, ")
    line = line.replace("cpu->WriteMemory16(", "cpu->WriteMemory16WithPages(tc_pages, ")
    line = line.replace("cpu->ReadMemory8(", "cpu->ReadMemory8WithPages(tc_pages, ")
    line = line.replace("cpu->WriteMemory8(", "cpu->WriteMemory8WithPages(tc_pages, ")
    line = line.replace("cpu->FastPage(vaddr)", "tc_pages[vaddr >> ARMul_State::PAGE_BITS]")
    return line


o = []
w = o.append
w("// Generated by scripts/tools/gen_dyncom_tailcall.py from arm_dyncom_interpreter.cpp and")
w("// vfpinstr.cpp. Do not edit; re-run the script after changing either file.")
w("// Included at the end of arm_dyncom_interpreter.cpp (needs the macros defined there).")
w("")
for labels, _ in all_groups:
    name = labels[-1]
    if name in ("DISPATCH", "END"):
        continue  # already forward-declared with [[gnu::noinline]]
    w(f"static TC_CC unsigned TC_{name}(TC_ARGS);")
w("")
w(f"static constexpr TcHandler tc_table[{len(order)}] = {{")
for lab in order:
    w(f"    {fn_of[lab]},")
w("};")
w("")
w("static void* LookupTcFn(unsigned idx) {")
w("    return reinterpret_cast<void*>(tc_table[idx]);")
w("}")
w("")
w("#ifdef ENABLE_GDBSTUB // breakpoints are not checked on this path")
w("#undef GDB_BP_CHECK")
w("#define GDB_BP_CHECK")
w("#endif")
w("#undef INC_PC")
w("#undef INC_PC_STUB")
w("#undef FETCH_INST")
w("#undef GOTO_NEXT_INST")
w("#undef LOAD_NZCVT")
w("#undef FUSED_SECOND_INST_TICK")
w("#define LOAD_NZCVT                                                                                 \\")
w("    cpu->NFlag = (cpu->Cpsr >> 31);                                                                \\")
w("    cpu->ZFlag = (cpu->Cpsr >> 30) & 1;                                                            \\")
w("    cpu->CFlag = (cpu->Cpsr >> 29) & 1;                                                            \\")
w("    cpu->VFlag = (cpu->Cpsr >> 28) & 1;                                                            \\")
w("    cpu->TFlag = (cpu->Cpsr >> 5) & 1;                                                             \\")
w("    cpu->RefreshPagePointers();                                                                    \\")
w("    tc_pages = cpu->page_pointers;")
w("#define FUSED_SECOND_INST_TICK                                                                     \\")
w("    if (remaining == 0) [[unlikely]] {                                                             \\")
w("        tc_pc += 4;                                                                                \\")
w("        TC_GOTO_END;                                                                               \\")
w("    }                                                                                              \\")
w("    remaining--;")
w("#define TC_GOTO_DISPATCH [[clang::musttail]] return TC_DISPATCH(TC_PASS)")
w("#define TC_GOTO_END [[clang::musttail]] return TC_END(TC_PASS)")
w("#define INC_PC(l)                                                                                  \\")
w("    (tc_next = reinterpret_cast<arm_inst*>(reinterpret_cast<char*>(inst_base) + sizeof(arm_inst) + \\")
w("                                           (l)))")
w("#define INC_PC_STUB                                                                                \\")
w("    (tc_next = reinterpret_cast<arm_inst*>(reinterpret_cast<char*>(inst_base) + sizeof(arm_inst)))")
w("#define FETCH_INST                                                                                 \\")
w("    if (inst_base->br != TransExtData::NON_BRANCH) [[unlikely]] {                                  \\")
w("        TC_GOTO_DISPATCH;                                                                          \\")
w("    }                                                                                              \\")
w("    inst_base = tc_next")
w("#define GOTO_NEXT_INST                                                                             \\")
w("    if (remaining == 0) [[unlikely]] {                                                             \\")
w("        TC_GOTO_END;                                                                               \\")
w("    }                                                                                              \\")
w("    remaining--;                                                                                   \\")
w("    [[clang::musttail]] return reinterpret_cast<TcHandler>(inst_base->tc_fn)(TC_PASS)")
w("")

for labels, body in all_groups:
    name = labels[-1]
    if len(labels) > 1:
        w(f"// {', '.join(labels)}")
    attr = "[[gnu::noinline]] " if name in ("DISPATCH", "END") else ""
    w(f"{attr}static TC_CC unsigned TC_{name}(TC_ARGS) {{")
    w("    [[maybe_unused]] unsigned int addr;")
    w("    [[maybe_unused]] arm_inst* tc_next = inst_base;")

    if name == "DISPATCH":
        w("    std::size_t ptr;")
        w("#ifdef ENABLE_GDBSTUB")
        w("    [[maybe_unused]] GDBStub::BreakpointAddress breakpoint_data{};")
        w("#endif")
        w("    cpu->Reg[15] = tc_pc;")
        for l in body:
            l = l.replace("goto END;", "TC_GOTO_END;")
            if "inst_base = (arm_inst*)&trans_cache_buf[ptr];" in l:
                w("    tc_pc = cpu->Reg[15];")
                l = l.replace(
                    "inst_base = (arm_inst*)&trans_cache_buf[ptr];",
                    "inst_base = reinterpret_cast<arm_inst*>(cache_base + ptr);",
                )
            assert "goto " not in strip_code(l), f"{name}: {l}"
            w(l)

    elif name in ("END", "INIT_INST_LENGTH"):
        w("    cpu->Reg[15] = tc_pc;")
        for l in body:
            if "cpu->NumInstrsToExecute = 0;" in l:
                w("    const u64 executed = cpu->NumInstrsToExecute - remaining;")
                w(l)
            elif "return num_instrs;" in l:
                w(l.replace("return num_instrs;", "return static_cast<unsigned>(executed);"))
            else:
                w(l)

    elif name == "SWI_INST":
        w("    cpu->Reg[15] = tc_pc;")
        skip = 0
        for l in body:
            if skip > 0:
                skip -= 1
                continue
            if "GetTimer().AddTicks(num_instrs);" in l:
                w("            const u64 executed = cpu->NumInstrsToExecute - remaining;")
                w("            cpu->system.GetRunningCore().GetTimer().AddTicks(executed);")
                w("            cpu->NumInstrsToExecute = remaining;")
                skip = 3  # skip original NumInstrsToExecute = ... (2 lines) + num_instrs = 0;
                continue
            l = rewrite_mem(l)
            l = l.replace("goto DISPATCH;", "{ tc_pc = cpu->Reg[15]; TC_GOTO_DISPATCH; }")
            l = l.replace("goto END;", "{ tc_pc = cpu->Reg[15]; TC_GOTO_END; }")
            if "cpu->RefreshPagePointers();" in l:
                w(l)
                w("            tc_pages = cpu->page_pointers;")
                w("            remaining = cpu->NumInstrsToExecute;")
                continue
            if l.strip() == "FETCH_INST;":
                w("    tc_pc = cpu->Reg[15];")
                w(l)
                continue
            assert "goto " not in strip_code(l), f"{name}: {l}"
            w(l)

    elif name == "CDP_INST":
        w("    cpu->Reg[15] = tc_pc;")
        for l in body:
            if "cpu->NumInstrsToExecute = 0;" in l:
                w("        const u64 executed = cpu->NumInstrsToExecute - remaining;")
                w(l)
            elif "return num_instrs;" in l:
                w(l.replace("return num_instrs;", "return static_cast<unsigned>(executed);"))
            elif l.strip() == "FETCH_INST;":
                w("    tc_pc = cpu->Reg[15];")
                w(l)
            else:
                assert "goto " not in strip_code(l), f"{name}: {l}"
                w(l)

    elif name in PC_CLEAN_HANDLERS:
        for l in body:
            l = rewrite_mem(l)
            l = l.replace("cpu->Reg[15] += 4;", "tc_pc += 4;")
            l = l.replace(
                "inst_base = (arm_inst*)&trans_cache_buf[ptr];",
                "inst_base = tc_next;",
            )
            l = l.replace("goto DISPATCH;", "TC_GOTO_DISPATCH;")
            l = l.replace("goto END;", "TC_GOTO_END;")
            assert "goto " not in strip_code(l), f"{name}: {l}"
            w(l)

    elif name in PC_BRANCH_HANDLERS:
        w("    std::size_t ptr;")
        for l in body:
            l = rewrite_mem(l)
            l = l.replace("SET_PC;", "tc_pc = tc_pc + 8 + inst_cream->signed_immed_24;")
            l = l.replace("LINK_RTN_ADDR;", "cpu->Reg[14] = tc_pc + 4;")
            l = l.replace("cpu->Reg[15] = cpu->Reg[15] + 12 + inst_cream->signed_immed_24;",
                          "tc_pc = tc_pc + 12 + inst_cream->signed_immed_24;")
            l = l.replace("cpu->Reg[15] += 8;", "tc_pc += 8;")
            l = l.replace("cpu->Reg[15] += 4;", "tc_pc += 4;")
            l = l.replace("LookupCachedBlock(cpu, cpu->Reg[15])", "LookupCachedBlock(cpu, tc_pc)")
            l = l.replace(
                "inst_base = (arm_inst*)&trans_cache_buf[ptr];",
                "inst_base = reinterpret_cast<arm_inst*>(cache_base + ptr);",
            )
            l = l.replace("goto DISPATCH;", "TC_GOTO_DISPATCH;")
            l = l.replace("goto END;", "TC_GOTO_END;")
            assert "goto " not in strip_code(l), f"{name}: {l}"
            w(l)

    elif name in ("STM_FAST_INST", "STM_FAST_AL_INST"):
        for l in body:
            l = rewrite_mem(l)
            l = l.replace("cpu->Reg[15] + 8", "tc_pc + 8")
            l = l.replace("[cpu, base, rn = inst_cream->Rn]", "[cpu, base, rn = inst_cream->Rn, tc_pc]")
            l = l.replace("cpu->Reg[15] += 4;", "tc_pc += 4;")
            l = l.replace(
                "inst_base = (arm_inst*)&trans_cache_buf[ptr];",
                "inst_base = tc_next;",
            )
            l = l.replace("goto DISPATCH;", "TC_GOTO_DISPATCH;")
            l = l.replace("goto END;", "TC_GOTO_END;")
            assert "goto " not in strip_code(l), f"{name}: {l}"
            w(l)

    elif name in ("LDM_FAST_INST", "LDM_FAST_AL_INST"):
        for l in body:
            l = rewrite_mem(l)
            l = l.replace("cpu->Reg[15] += 4;", "tc_pc += 4;")
            if "ptr = block;" in l:
                continue
            l = l.replace(
                "inst_base = (arm_inst*)&trans_cache_buf[ptr];",
                "inst_base = reinterpret_cast<arm_inst*>(cache_base + block);",
            )
            l = l.replace("goto DISPATCH;", "TC_GOTO_DISPATCH;")
            l = l.replace("goto END;", "TC_GOTO_END;")
            w(l)
            if "cpu->Reg[15] &= 0xFFFFFFFE;" in l:
                w("            tc_pc = cpu->Reg[15];")

    else:
        w("    cpu->Reg[15] = tc_pc;")
        for l in body:
            l = rewrite_mem(l)
            if l.strip() == "ptr = block;":
                continue
            l = l.replace(
                "inst_base = (arm_inst*)&trans_cache_buf[ptr];",
                "inst_base = reinterpret_cast<arm_inst*>(cache_base + block);",
            )
            l = l.replace("goto DISPATCH;", "{ tc_pc = cpu->Reg[15]; TC_GOTO_DISPATCH; }")
            l = l.replace("goto END;", "{ tc_pc = cpu->Reg[15]; TC_GOTO_END; }")
            if l.strip() == "FETCH_INST;":
                w("    { tc_pc = cpu->Reg[15]; FETCH_INST; }")
                continue
            if l.strip() == "GOTO_NEXT_INST;":
                w("    { tc_pc = cpu->Reg[15]; GOTO_NEXT_INST; }")
                continue
            assert "goto " not in strip_code(l), f"{name}: {l}"
            w(l)
            if "cpu->RefreshPagePointers();" in l:
                w("    tc_pages = cpu->page_pointers;")

    w("}")
    w("")

w("#undef TC_GOTO_DISPATCH")
w("#undef TC_GOTO_END")

out_text = "\n".join(o) + "\n"
assert "num_instrs" not in out_text, "leftover num_instrs in generated tailcall .inc!"
assert "trans_cache_buf[" not in out_text, "leftover trans_cache_buf[ in generated tailcall .inc!"
open(out, "w").write(out_text)
print(f"{len(all_groups)} handlers, table {len(order)}", file=sys.stderr)
