// 统一内存：C++ 侧存储 + DPI 接口 + ELF 加载
#include "sim.h"

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <stdexcept>
#include <vector>

#include "svdpi.h"

namespace sim {

static uint8_t* g_ram = nullptr;

void mem_init() {
    if (g_ram) return;
    // calloc 由操作系统按需分配物理页，256 MB 不会立刻占满内存
    g_ram = static_cast<uint8_t*>(std::calloc(RAM_SIZE, 1));
    if (!g_ram) throw std::runtime_error("failed to allocate RAM");
}

bool mem_in_range(uint32_t addr, uint32_t len) {
    return addr >= RAM_BASE && (uint64_t)addr + len <= (uint64_t)RAM_BASE + RAM_SIZE;
}

uint8_t* mem_ptr(uint32_t addr) {
    return mem_in_range(addr) ? g_ram + (addr - RAM_BASE) : nullptr;
}

uint32_t mem_read_word(uint32_t addr) {
    uint8_t* p = mem_ptr(addr & ~3u);
    if (!p) return 0;
    uint32_t v;
    std::memcpy(&v, p, 4);
    return v;
}

// ---------------------------------------------------------------- ELF32 加载
namespace {
#pragma pack(push, 1)
struct Elf32_Ehdr {
    uint8_t  e_ident[16];
    uint16_t e_type, e_machine;
    uint32_t e_version, e_entry, e_phoff, e_shoff, e_flags;
    uint16_t e_ehsize, e_phentsize, e_phnum, e_shentsize, e_shnum, e_shstrndx;
};
struct Elf32_Phdr {
    uint32_t p_type, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, p_flags, p_align;
};
#pragma pack(pop)
constexpr uint32_t PT_LOAD    = 1;
constexpr uint16_t EM_RISCV   = 243;
}  // namespace

uint32_t load_elf(const std::string& path) {
    std::ifstream f(path, std::ios::binary);
    if (!f) throw std::runtime_error("cannot open ELF: " + path);
    std::vector<uint8_t> buf((std::istreambuf_iterator<char>(f)), {});

    if (buf.size() < sizeof(Elf32_Ehdr)) throw std::runtime_error("ELF too small");
    Elf32_Ehdr eh;
    std::memcpy(&eh, buf.data(), sizeof(eh));
    if (std::memcmp(eh.e_ident, "\x7f" "ELF", 4) != 0) throw std::runtime_error("not an ELF file");
    if (eh.e_ident[4] != 1) throw std::runtime_error("not ELF32 (need -march=rv32*)");
    if (eh.e_machine != EM_RISCV) throw std::runtime_error("not a RISC-V ELF");

    for (int i = 0; i < eh.e_phnum; i++) {
        Elf32_Phdr ph;
        size_t off = eh.e_phoff + (size_t)i * eh.e_phentsize;
        if (off + sizeof(ph) > buf.size()) throw std::runtime_error("bad program header");
        std::memcpy(&ph, buf.data() + off, sizeof(ph));
        if (ph.p_type != PT_LOAD || ph.p_memsz == 0) continue;

        uint32_t addr = ph.p_paddr;
        if (!mem_in_range(addr, ph.p_memsz)) {
            char msg[128];
            std::snprintf(msg, sizeof(msg), "segment 0x%08x+0x%x outside RAM", addr, ph.p_memsz);
            throw std::runtime_error(msg);
        }
        if (ph.p_offset + ph.p_filesz > buf.size()) throw std::runtime_error("bad segment");
        std::memcpy(mem_ptr(addr), buf.data() + ph.p_offset, ph.p_filesz);
        std::memset(mem_ptr(addr) + ph.p_filesz, 0, ph.p_memsz - ph.p_filesz);
    }
    return eh.e_entry;
}

}  // namespace sim

// ---------------------------------------------------------------- DPI 接口
extern "C" svBit dpi_mem_valid(unsigned int addr) {
    return sim::mem_in_range(addr & ~3u, 4);
}

extern "C" unsigned int dpi_mem_read(unsigned int addr) {
    uint8_t* p = sim::mem_ptr(addr & ~3u);
    if (!p) return 0;
    uint32_t v;
    std::memcpy(&v, p, 4);   // 主机为小端
    return v;
}

extern "C" void dpi_mem_write(unsigned int addr, unsigned int data, unsigned char strb) {
    uint8_t* p = sim::mem_ptr(addr & ~3u);
    if (!p) return;
    for (int b = 0; b < 4; b++)
        if (strb & (1u << b)) p[b] = (uint8_t)(data >> (8 * b));
}
