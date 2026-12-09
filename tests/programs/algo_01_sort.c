// ==============================================================================
// test_sort.c - 多种排序算法对比测试
// 测试重点：密集的比较-分支、大量数组索引寻址、循环嵌套、
//          多种排序算法的不同内存访问模式、间接跳转
// ==============================================================================

#include <stdint.h>

#pragma GCC push_options
#pragma GCC optimize ("O0")

#define N 40

int32_t arr_orig[N];  // 原始数组 (固定值)
int32_t arr[N];       // 工作数组

// ==========================================
// 1. 冒泡排序 (O(N^2), 密集 Load/Store + 比较)
// ==========================================
void bubble_sort(int32_t a[], int n) {
    for (int i = 0; i < n - 1; i++) {
        for (int j = 0; j < n - 1 - i; j++) {
            if (a[j] > a[j + 1]) {
                int32_t t = a[j];
                a[j] = a[j + 1];
                a[j + 1] = t;
            }
        }
    }
}

// ==========================================
// 2. 插入排序
// ==========================================
void insertion_sort(int32_t a[], int n) {
    for (int i = 1; i < n; i++) {
        int32_t key = a[i];
        int j = i - 1;
        while (j >= 0 && a[j] > key) {
            a[j + 1] = a[j];
            j--;
        }
        a[j + 1] = key;
    }
}

// ==========================================
// 3. 选择排序
// ==========================================
void selection_sort(int32_t a[], int n) {
    for (int i = 0; i < n - 1; i++) {
        int min_idx = i;
        for (int j = i + 1; j < n; j++) {
            if (a[j] < a[min_idx]) {
                min_idx = j;
            }
        }
        if (min_idx != i) {
            int32_t t = a[i];
            a[i] = a[min_idx];
            a[min_idx] = t;
        }
    }
}

// ==========================================
// 4. 希尔排序 (变步长插入排序)
// ==========================================
void shell_sort(int32_t a[], int n) {
    for (int gap = n / 2; gap > 0; gap /= 2) {
        for (int i = gap; i < n; i++) {
            int32_t key = a[i];
            int j = i;
            while (j >= gap && a[j - gap] > key) {
                a[j] = a[j - gap];
                j -= gap;
            }
            a[j] = key;
        }
    }
}

// ==========================================
// 5. 验证排序结果
// ==========================================
int verify_sorted(int32_t a[], int n) {
    for (int i = 0; i < n - 1; i++) {
        if (a[i] > a[i + 1]) return 0;
    }
    return 1;
}

// ==========================================
// 6. 拷贝数组
// ==========================================
void copy_array(int32_t dst[], int32_t src[], int n) {
    for (int i = 0; i < n; i++) {
        dst[i] = src[i];
    }
}

// ==========================================
// 主函数
// ==========================================
int main() {
    int all_passed = 1;

    // 初始化原始数组 (逐元素赋值，避免 .data 段)
    int32_t init_vals[N];
    init_vals[0]  = 42;  init_vals[1]  = 17;  init_vals[2]  = 89;  init_vals[3]  = 3;   init_vals[4]  = 56;
    init_vals[5]  = 99;  init_vals[6]  = 24;  init_vals[7]  = 78;  init_vals[8]  = 12;  init_vals[9]  = 65;
    init_vals[10] = 42;  init_vals[11] = 17;  init_vals[12] = 89;  init_vals[13] = 3;   init_vals[14] = 56;
    init_vals[15] = 99;  init_vals[16] = 24;  init_vals[17] = 78;  init_vals[18] = 12;  init_vals[19] = 65;
    init_vals[20] = 100; init_vals[21] = 0;   init_vals[22] = -5;  init_vals[23] = 33;  init_vals[24] = 71;
    init_vals[25] = 50;  init_vals[26] = 88;  init_vals[27] = 19;  init_vals[28] = 44;  init_vals[29] = 61;
    init_vals[30] = -100;init_vals[31] = 127; init_vals[32] = 1;   init_vals[33] = 200; init_vals[34] = -50;
    init_vals[35] = 75;  init_vals[36] = 90;  init_vals[37] = 11;  init_vals[38] = 55;  init_vals[39] = 81;

    copy_array(arr_orig, init_vals, N);

    // ---------- 冒泡排序 ----------
    copy_array(arr, arr_orig, N);
    bubble_sort(arr, N);
    if (!verify_sorted(arr, N)) all_passed = 0;
    if (arr[0] != -100 || arr[N - 1] != 200) all_passed = 0;

    // ---------- 插入排序 ----------
    copy_array(arr, arr_orig, N);
    insertion_sort(arr, N);
    if (!verify_sorted(arr, N)) all_passed = 0;
    if (arr[0] != -100 || arr[N - 1] != 200) all_passed = 0;

    // ---------- 选择排序 ----------
    copy_array(arr, arr_orig, N);
    selection_sort(arr, N);
    if (!verify_sorted(arr, N)) all_passed = 0;
    if (arr[0] != -100 || arr[N - 1] != 200) all_passed = 0;

    // ---------- 希尔排序 ----------
    copy_array(arr, arr_orig, N);
    shell_sort(arr, N);
    if (!verify_sorted(arr, N)) all_passed = 0;
    if (arr[0] != -100 || arr[N - 1] != 200) all_passed = 0;

    // ---------- 结果输出 ----------
    return (all_passed) ? 0 : 1;
}

#pragma GCC pop_options
