// ==============================================================================
// test_hashtable.c - 哈希表测试
// 测试重点：指针数组间接寻址、链式结构体遍历、
//          字符串散列、内存分配模拟 (静态池)、碰撞处理
// ==============================================================================

#include <stdint.h>

#pragma GCC push_options
#pragma GCC optimize ("O0")

#define HT_SIZE 32
#define MAX_ENTRIES 64

// 哈希表条目
typedef struct ht_entry {
    uint32_t key;
    int32_t  value;
    struct ht_entry* next;  // 链表解决碰撞
    int used;
} ht_entry_t;

// 静态内存池
ht_entry_t entry_pool[MAX_ENTRIES];
int pool_idx = 0;

// 哈希表 (数组 + 链表)
ht_entry_t* table[HT_SIZE];

// ==========================================
// 1. 哈希函数 (简单乘法散列)
// ==========================================
uint32_t hash_func(uint32_t key) {
    // 黄金比例散列: key * 2654435761 >> (32 - 5) (5 = log2(32))
    uint32_t h = key * 2654435761u;
    return (h >> 27) & 0x1F;  // 取高 5 位 = 0..31
}

// ==========================================
// 2. 分配条目
// ==========================================
ht_entry_t* alloc_entry() {
    if (pool_idx >= MAX_ENTRIES) return (ht_entry_t*)0;
    ht_entry_t* e = &entry_pool[pool_idx];
    e->used = 1;
    e->next = (ht_entry_t*)0;
    pool_idx++;
    return e;
}

// ==========================================
// 3. 插入 (链地址法)
// ==========================================
int ht_insert(uint32_t key, int32_t value) {
    uint32_t idx = hash_func(key);
    ht_entry_t* new_entry = alloc_entry();
    if (new_entry == (ht_entry_t*)0) return 0;

    new_entry->key = key;
    new_entry->value = value;

    // 头插法: 新条目插入链表头部
    new_entry->next = table[idx];
    table[idx] = new_entry;
    return 1;
}

// ==========================================
// 4. 查找
// ==========================================
int ht_find(uint32_t key, int32_t* value) {
    uint32_t idx = hash_func(key);
    ht_entry_t* cur = table[idx];

    while (cur != (ht_entry_t*)0) {
        if (cur->key == key) {
            *value = cur->value;
            return 1;  // 找到
        }
        cur = cur->next;
    }
    return 0;  // 未找到
}

// ==========================================
// 5. 更新 (找到则修改，否则插入)
// ==========================================
int ht_update(uint32_t key, int32_t new_value) {
    uint32_t idx = hash_func(key);
    ht_entry_t* cur = table[idx];

    while (cur != (ht_entry_t*)0) {
        if (cur->key == key) {
            cur->value = new_value;
            return 1;  // 更新成功
        }
        cur = cur->next;
    }
    // 不存在则插入
    return ht_insert(key, new_value);
}

// ==========================================
// 6. 删除
// ==========================================
int ht_delete(uint32_t key) {
    uint32_t idx = hash_func(key);
    ht_entry_t* cur = table[idx];
    ht_entry_t* prev = (ht_entry_t*)0;

    while (cur != (ht_entry_t*)0) {
        if (cur->key == key) {
            if (prev == (ht_entry_t*)0) {
                table[idx] = cur->next;  // 删除头节点
            } else {
                prev->next = cur->next;  // 删除中间/尾节点
            }
            cur->used = 0;
            return 1;
        }
        prev = cur;
        cur = cur->next;
    }
    return 0;  // 未找到
}

// ==========================================
// 7. 计数
// ==========================================
int ht_count() {
    int count = 0;
    for (int i = 0; i < HT_SIZE; i++) {
        ht_entry_t* cur = table[i];
        while (cur != (ht_entry_t*)0) {
            count++;
            cur = cur->next;
        }
    }
    return count;
}

// ==========================================
// 8. 遍历所有条目求和
// ==========================================
int32_t ht_sum_values() {
    int32_t sum = 0;
    for (int i = 0; i < HT_SIZE; i++) {
        ht_entry_t* cur = table[i];
        while (cur != (ht_entry_t*)0) {
            sum += cur->value;
            cur = cur->next;
        }
    }
    return sum;
}

// ==========================================
// 初始化
// ==========================================
void ht_init() {
    pool_idx = 0;
    for (int i = 0; i < HT_SIZE; i++) table[i] = (ht_entry_t*)0;
    for (int i = 0; i < MAX_ENTRIES; i++) {
        entry_pool[i].used = 0;
        entry_pool[i].next = (ht_entry_t*)0;
    }
}

// ==========================================
// 主测试
// ==========================================
int main() {
    int passed = 1;

    // --- 测试 1: 基本插入 + 查找 ---
    ht_init();
    ht_insert(100, 1000);
    ht_insert(200, 2000);
    ht_insert(300, 3000);

    int32_t val;
    if (!ht_find(100, &val) || val != 1000) passed = 0;
    if (!ht_find(200, &val) || val != 2000) passed = 0;
    if (!ht_find(300, &val) || val != 3000) passed = 0;
    if (ht_find(999, &val)) passed = 0;  // 不应存在

    // --- 测试 2: 更新 ---
    ht_update(100, 1111);
    if (!ht_find(100, &val) || val != 1111) passed = 0;
    ht_update(400, 4444);  // 不存在的 key，应插入
    if (!ht_find(400, &val) || val != 4444) passed = 0;

    // --- 测试 3: 碰撞处理 ---
    ht_init();
    // 插入多个 key 确保碰撞
    for (int i = 0; i < 40; i++) {
        ht_insert(i * HT_SIZE + i, i * 100);  // 相同的 hash
    }
    // 所有 key 都应该能查到
    for (int i = 0; i < 40; i++) {
        if (!ht_find(i * HT_SIZE + i, &val)) { passed = 0; break; }
        if (val != i * 100) { passed = 0; break; }
    }

    // --- 测试 4: 删除 ---
    ht_init();
    ht_insert(1, 10);
    ht_insert(2, 20);
    ht_insert(3, 30);

    ht_delete(2);
    if (ht_find(2, &val)) passed = 0;  // 应该已被删除
    if (!ht_find(1, &val) || val != 10) passed = 0;  // 1 不受影响
    if (!ht_find(3, &val) || val != 30) passed = 0;  // 3 不受影响

    ht_delete(1);
    ht_delete(3);
    if (ht_count() != 0) passed = 0;

    // --- 测试 5: 大量插入 + 求和 ---
    ht_init();
    int32_t expected_sum = 0;
    for (int i = 0; i < 50; i++) {
        ht_insert(i * 7, i * 11);
        expected_sum += i * 11;
    }
    if (ht_sum_values() != expected_sum) passed = 0;
    if (ht_count() != 50) passed = 0;

    // --- 结果 ---
    return (passed) ? 0 : 1;
}

#pragma GCC pop_options
