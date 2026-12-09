// ==============================================================================
// test_linkedlist.c - 链表与指针追逐测试
// 测试重点：指针解引用、内存间接寻址、Load-Use 数据依赖、
//          动态结构体访问、指针追逐 (pointer chasing) 的延迟压力
// ==============================================================================

#include <stdint.h>

#pragma GCC push_options
#pragma GCC optimize ("O0")

// 链表节点结构体
typedef struct node {
    int32_t value;
    struct node* next;
    struct node* prev;  // 双向链表
} node_t;

// 在 DRAM 中分配节点数组 (避免栈溢出)
node_t pool[50];

// ==========================================
// 1. 构建双向链表
// ==========================================
int build_list(node_t* pool, int n, node_t** head, node_t** tail) {
    for (int i = 0; i < n; i++) {
        pool[i].value = i * 3 + 7;  // 填充: 7, 10, 13, 16, ...
        pool[i].prev = (i > 0) ? &pool[i - 1] : (node_t*)0;
        pool[i].next = (i < n - 1) ? &pool[i + 1] : (node_t*)0;
    }
    *head = &pool[0];
    *tail = &pool[n - 1];
    return 1;
}

// ==========================================
// 2. 正向遍历 (指针追逐)
// ==========================================
int forward_traverse(node_t* head, int expected_count, int* sum_out) {
    int count = 0;
    int sum = 0;
    node_t* cur = head;

    while (cur != (node_t*)0) {
        sum += cur->value;
        count++;
        cur = cur->next;  // 指针追逐: Load 地址 -> 下一次 Load 的基址
    }

    *sum_out = sum;
    return count;
}

// ==========================================
// 3. 反向遍历
// ==========================================
int backward_traverse(node_t* tail, int expected_count, int* sum_out) {
    int count = 0;
    int sum = 0;
    node_t* cur = tail;

    while (cur != (node_t*)0) {
        sum += cur->value;
        count++;
        cur = cur->prev;
    }

    *sum_out = sum;
    return count;
}

// ==========================================
// 4. 查找与修改
// ==========================================
int find_and_modify(node_t* head, int target_val, int new_val) {
    node_t* cur = head;
    int found = 0;

    while (cur != (node_t*)0) {
        if (cur->value == target_val) {
            cur->value = new_val;
            found = 1;
            break;
        }
        cur = cur->next;
    }

    return found;
}

// ==========================================
// 5. 链表反转 (原地)
// ==========================================
node_t* reverse_list(node_t* head) {
    node_t* prev = (node_t*)0;
    node_t* cur = head;
    node_t* next;

    while (cur != (node_t*)0) {
        next = cur->next;      // 保存下一个
        cur->next = prev;      // 反转指针
        cur->prev = next;      // 更新 prev 指针 (双向)
        prev = cur;
        cur = next;
    }

    return prev;  // 新的头节点
}

// ==========================================
// 6. 检测环 (Floyd 判圈算法)
// ==========================================
int has_cycle(node_t* head) {
    if (head == (node_t*)0) return 0;

    node_t* slow = head;
    node_t* fast = head;

    while (fast != (node_t*)0 && fast->next != (node_t*)0) {
        slow = slow->next;
        fast = fast->next->next;
        if (slow == fast) return 1;  // 有环
    }

    return 0;  // 无环
}

// ==========================================
// 主测试逻辑
// ==========================================
int main() {
    int all_passed = 1;

    // ---------- 构建 20 节点链表 ----------
    node_t* head;
    node_t* tail;
    build_list(pool, 20, &head, &tail);

    // ---------- 测试 1: 正向遍历 ----------
    int fwd_sum;
    int fwd_count = forward_traverse(head, 20, &fwd_sum);
    if (fwd_count != 20) all_passed = 0;
    // sum = 7+10+13+...+64 (等差数列，d=3, n=20)
    // = n*(a1+an)/2 = 20*(7+64)/2 = 20*71/2 = 710
    if (fwd_sum != 710) all_passed = 0;

    // ---------- 测试 2: 反向遍历 ----------
    int rev_sum;
    int rev_count = backward_traverse(tail, 20, &rev_sum);
    if (rev_count != 20) all_passed = 0;
    if (rev_sum != 710) all_passed = 0;

    // ---------- 测试 3: 查找与修改 ----------
    int found = find_and_modify(head, 25, 999);  // 25 = 6*3+7
    if (!found) all_passed = 0;

    // 重新遍历检查修改
    fwd_count = forward_traverse(head, 20, &fwd_sum);
    // 期望和: 710 - 25 + 999 = 1684
    if (fwd_sum != 1684) all_passed = 0;

    // ---------- 测试 4: 链表反转 ----------
    head = reverse_list(head);

    // 反转后正向遍历 (原链表变为反向)
    fwd_count = forward_traverse(head, 20, &fwd_sum);
    if (fwd_count != 20) all_passed = 0;
    if (fwd_sum != 1684) all_passed = 0;

    // 再反转回来
    head = reverse_list(head);
    fwd_count = forward_traverse(head, 20, &fwd_sum);
    if (fwd_sum != 1684) all_passed = 0;

    // ---------- 测试 5: 环检测 ----------
    int cycle = has_cycle(head);
    if (cycle != 0) all_passed = 0;  // 正常链表不应该有环

    // 手动制造一个环
    tail->next = head->next->next;  // 尾节点指向第 3 个节点
    cycle = has_cycle(head);
    if (cycle != 1) all_passed = 0;  // 现在应该有环

    // 修复链表
    tail->next = (node_t*)0;

    // ---------- 结果输出 ----------
    return (all_passed) ? 0 : 1;
}

#pragma GCC pop_options
