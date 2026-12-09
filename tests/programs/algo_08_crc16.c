/* 纯软件 CoreMark 反射 CRC16 测试（原 scrc16.c 去除自定义指令） */
#include "simlib.h"

static uint16_t crc8_ref(uint8_t data, uint16_t crc) {
    for (uint32_t bit = 0; bit < 8; ++bit) {
        uint32_t mix = ((data >> bit) & 1u) ^ (crc & 1u);
        crc >>= 1;
        if (mix) crc ^= 0xa001u;
    }
    return crc;
}

static uint16_t crc16_ref(uint16_t data, uint16_t crc) {
    crc = crc8_ref((uint8_t)data, crc);
    return crc8_ref((uint8_t)(data >> 8), crc);
}

/* 查表法 CRC16，和逐位实现交叉校验 */
static uint16_t crc16_lut(uint16_t data, uint16_t crc) {
    static const uint16_t lut[16] = {
        0x0000u, 0xcc01u, 0xd801u, 0x1400u,
        0xf001u, 0x3c00u, 0x2800u, 0xe401u,
        0xa001u, 0x6c00u, 0x7800u, 0xb401u,
        0x5000u, 0x9c01u, 0x8801u, 0x4400u
    };
    for (int nib = 0; nib < 4; ++nib) {
        uint16_t idx = (uint16_t)((crc ^ (data >> (nib * 4))) & 0xfu);
        crc = (uint16_t)((crc >> 4) ^ lut[idx]);
    }
    return crc;
}

static volatile uint32_t load_data_source = 0x0000a55au;
static volatile uint32_t load_crc_source  = 0x00001357u;

int main(void) {
    static const uint16_t data[] = {
        0x0000u, 0x0001u, 0x1234u, 0x8000u,
        0xffffu, 0xbeefu, 0xa55au, 0x5aa5u
    };
    static const uint16_t seeds[] = {
        0x0000u, 0xffffu, 0x18f2u, 0x1357u,
        0x2468u, 0xc64eu, 0x8001u, 0x7ffeu
    };

    for (uint32_t i = 0; i < sizeof(data) / sizeof(data[0]); ++i) {
        CHECK(crc16_lut(data[i], seeds[i]) == crc16_ref(data[i], seeds[i]));
    }

    uint16_t chain_lut = crc16_lut(0xbeefu, crc16_lut(0x1234u, 0x18f2u));
    uint16_t chain_ref = crc16_ref(0xbeefu, crc16_ref(0x1234u, 0x18f2u));
    CHECK(chain_lut == chain_ref);

    CHECK(crc16_lut((uint16_t)load_data_source, 0x18f2u) ==
          crc16_ref((uint16_t)load_data_source, 0x18f2u));
    CHECK(crc16_lut(0xbeefu, (uint16_t)load_crc_source) ==
          crc16_ref(0xbeefu, (uint16_t)load_crc_source));

    return 0;
}
