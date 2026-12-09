// ==============================================================================
// test_ringbuf.c - 环形缓冲区测试
// 测试重点：循环指针回绕、取模运算密集、生产者-消费者模式、
//          Store-Load 交替、满/空边界条件、指针追逐
// ==============================================================================

#include <stdint.h>

#pragma GCC push_options
#pragma GCC optimize ("O0")

#define RB_SIZE 64  // 必须是 2 的幂，方便用位掩码代替取模

// 环形缓冲区结构
typedef struct {
    uint32_t buffer[RB_SIZE];
    int head;     // 写指针
    int tail;     // 读指针
    int count;    // 当前元素数
} ringbuf_t;

ringbuf_t rb;

// ==========================================
// 1. 环形缓冲区初始化
// ==========================================
void rb_init(ringbuf_t* rb) {
    rb->head = 0;
    rb->tail = 0;
    rb->count = 0;
    for (int i = 0; i < RB_SIZE; i++) {
        rb->buffer[i] = 0xDEAD0000 + i;  // 标记为已初始化
    }
}

// ==========================================
// 2. 写入 (如果满则失败)
// ==========================================
int rb_write(ringbuf_t* rb, uint32_t val) {
    if (rb->count >= RB_SIZE) return 0;  // 满

    rb->buffer[rb->head] = val;
    rb->head = (rb->head + 1) & (RB_SIZE - 1);  // 位掩码取模 (无除法)
    rb->count++;
    return 1;
}

// ==========================================
// 3. 读取 (如果空则失败)
// ==========================================
int rb_read(ringbuf_t* rb, uint32_t* val) {
    if (rb->count <= 0) return 0;  // 空

    *val = rb->buffer[rb->tail];
    rb->tail = (rb->tail + 1) & (RB_SIZE - 1);
    rb->count--;
    return 1;
}

// ==========================================
// 4. 批量写入
// ==========================================
int rb_write_bulk(ringbuf_t* rb, uint32_t* data, int n) {
    int written = 0;
    for (int i = 0; i < n; i++) {
        if (!rb_write(rb, data[i])) break;
        written++;
    }
    return written;
}

// ==========================================
// 5. 批量读取
// ==========================================
int rb_read_bulk(ringbuf_t* rb, uint32_t* data, int n) {
    int read = 0;
    for (int i = 0; i < n; i++) {
        if (!rb_read(rb, &data[i])) break;
        read++;
    }
    return read;
}

// ==========================================
// 6. 写满再读空测试
// ==========================================
int test_fill_drain() {
    rb_init(&rb);

    // 写入 64 个元素填满
    for (int i = 0; i < RB_SIZE; i++) {
        if (!rb_write(&rb, 1000 + i)) return 0;
    }
    if (rb.count != RB_SIZE) return 0;

    // 再写应该失败 (满)
    if (rb_write(&rb, 9999)) return 0;

    // 读取 64 个元素清空
    uint32_t val;
    for (int i = 0; i < RB_SIZE; i++) {
        if (!rb_read(&rb, &val)) return 0;
        if (val != (uint32_t)(1000 + i)) return 0;
    }
    if (rb.count != 0) return 0;

    // 再读应该失败 (空)
    if (rb_read(&rb, &val)) return 0;

    return 1;
}

// ==========================================
// 7. 生产者-消费者交替 (Store 后立即 Load)
// ==========================================
int test_producer_consumer() {
    rb_init(&rb);

    // 交替写1读1，每次 Store 后紧跟 Load
    for (int i = 0; i < 32; i++) {
        if (!rb_write(&rb, i * 10)) return 0;
        uint32_t val;
        if (!rb_read(&rb, &val)) return 0;
        if (val != (uint32_t)(i * 10)) return 0;
    }

    if (rb.count != 0) return 0;

    return 1;
}

// ==========================================
// 8. 回绕边界测试 (Wrap-around)
// ==========================================
int test_wraparound() {
    rb_init(&rb);

    // 先写入 60 个 (离满差 4)
    for (int i = 0; i < 60; i++) {
        if (!rb_write(&rb, i)) return 0;
    }

    // 读取 50 个 (head 和 tail 都回绕过)
    uint32_t val;
    for (int i = 0; i < 50; i++) {
        if (!rb_read(&rb, &val)) return 0;
        if (val != (uint32_t)i) return 0;
    }

    // 再写 50 个 (head 回绕，count 增加)
    for (int i = 0; i < 50; i++) {
        if (!rb_write(&rb, 1000 + i)) return 0;
    }

    // 缓冲区应有 60 个元素 (60-50+50)
    if (rb.count != 60) return 0;

    // 验证剩余元素
    for (int i = 0; i < 10; i++) {
        if (!rb_read(&rb, &val)) return 0;
        if (val != (uint32_t)(50 + i)) return 0;
    }
    for (int i = 0; i < 50; i++) {
        if (!rb_read(&rb, &val)) return 0;
        if (val != (uint32_t)(1000 + i)) return 0;
    }

    if (rb.count != 0) return 0;

    return 1;
}

// ==========================================
// 9. 随机读写压力
// ==========================================
int test_random_rw() {
    rb_init(&rb);

    // 操作序列 (逐元素赋值，避免局部大数组触发 memcpy)
    int g_seq[16];
    g_seq[0] = 5;  g_seq[1] = 3;  g_seq[2] = 8;  g_seq[3] = 2;
    g_seq[4] = 10; g_seq[5] = 4;  g_seq[6] = 7;  g_seq[7] = 6;
    g_seq[8] = 3;  g_seq[9] = 9;  g_seq[10] = 5; g_seq[11] = 1;
    g_seq[12] = 8; g_seq[13] = 4; g_seq[14] = 6; g_seq[15] = 2;
    int g_n_ops = 16;

    uint32_t write_data[128];
    uint32_t read_data[128];

    for (int i = 0; i < 128; i++) write_data[i] = i * 7 + 13;

    int wi = 0, ri = 0;
    int total_written = 0, total_read = 0;

    // 交替进行随机长度读写
    for (int op = 0; op < g_n_ops; op++) {
        int len = g_seq[op];

        if (op % 2 == 0) {
            // 写入
            int w = rb_write_bulk(&rb, &write_data[wi], len);
            wi += w;
            total_written += w;
        } else {
            // 读取
            int r = rb_read_bulk(&rb, &read_data[ri], len);
            // 验证读取数据
            for (int j = 0; j < r; j++) {
                if (read_data[ri + j] != write_data[ri + j]) return 0;
            }
            ri += r;
            total_read += r;
        }
    }

    // 排空剩余
    while (rb.count > 0) {
        int r = rb_read_bulk(&rb, &read_data[ri], RB_SIZE);
        for (int j = 0; j < r; j++) {
            if (read_data[ri + j] != write_data[ri + j]) return 0;
        }
        ri += r;
        total_read += r;
    }

    if (total_read != total_written) return 0;

    return 1;
}

// ==========================================
// 主测试
// ==========================================
int main() {
    int passed = 1;

    if (!test_fill_drain())        passed = 0;
    if (!test_producer_consumer()) passed = 0;
    if (!test_wraparound())        passed = 0;
    if (!test_random_rw())         passed = 0;

    return (passed) ? 0 : 1;
}

#pragma GCC pop_options
