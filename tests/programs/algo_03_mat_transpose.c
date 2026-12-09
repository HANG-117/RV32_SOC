// ==============================================================================
// test_mat_trans.c - 矩阵转置与多维数组操作测试
// 测试重点：非连续内存访问 (步长跳跃)、行优先 vs 列优先遍历、
//          矩阵乘法变体、原地转置、多级 Load/Store 交错
// ==============================================================================

#include <stdint.h>

#pragma GCC push_options
#pragma GCC optimize ("O0")

#define N 16

int32_t mat[N][N];
int32_t mat_t[N][N];  // 转置结果
int32_t mat_r[N][N];  // 乘积结果

// ==========================================
// 1. 矩阵初始化 (行优先填充)
// ==========================================
void mat_init(int32_t m[N][N]) {
    for (int i = 0; i < N; i++) {
        for (int j = 0; j < N; j++) {
            m[i][j] = i * N + j + 1;  // 1, 2, 3, ... 256
        }
    }
}

// ==========================================
// 2. 矩阵转置 (密集非连续访问)
// 读是行优先 (连续)，写是列优先 (步长 N)
// ==========================================
void mat_transpose(int32_t src[N][N], int32_t dst[N][N]) {
    for (int i = 0; i < N; i++) {
        for (int j = 0; j < N; j++) {
            dst[j][i] = src[i][j];
            // dst[j][i] 写地址 = dst_base + (j*N + i)*4
            // 连续 j 递增时，写地址步长 = N*4 = 64 字节 (大跳跃)
        }
    }
}

// ==========================================
// 3. 原地转置 (读写同一矩阵，更危险)
// 用临时变量避免覆盖
// ==========================================
void mat_transpose_inplace(int32_t m[N][N]) {
    for (int i = 0; i < N; i++) {
        for (int j = i + 1; j < N; j++) {
            int32_t t = m[i][j];
            m[i][j] = m[j][i];
            m[j][i] = t;
        }
    }
}

// ==========================================
// 4. 矩阵乘法 (三重循环，密集 Load/Store)
// ==========================================
void mat_mul(int32_t a[N][N], int32_t b[N][N], int32_t c[N][N]) {
    for (int i = 0; i < N; i++) {
        for (int j = 0; j < N; j++) {
            int32_t sum = 0;
            for (int k = 0; k < N; k++) {
                sum += a[i][k] * b[k][j];
            }
            c[i][j] = sum;
        }
    }
}

// ==========================================
// 5. 列优先遍历 (缓存不友好，大量步长访问)
// ==========================================
int32_t col_sum(int32_t m[N][N]) {
    int32_t sum = 0;
    for (int j = 0; j < N; j++) {
        for (int i = 0; i < N; i++) {
            sum += m[i][j];  // 步长 N 的 Load
        }
    }
    return sum;
}

// ==========================================
// 6. 行优先遍历 (缓存友好，连续访问)
// ==========================================
int32_t row_sum(int32_t m[N][N]) {
    int32_t sum = 0;
    for (int i = 0; i < N; i++) {
        for (int j = 0; j < N; j++) {
            sum += m[i][j];  // 连续 Load
        }
    }
    return sum;
}

// ==========================================
// 7. 锯齿形访问 (Zigzag 扫描)
// ==========================================
int32_t zigzag_sum(int32_t m[N][N]) {
    int32_t sum = 0;
    for (int i = 0; i < N; i++) {
        if (i % 2 == 0) {
            // 偶数行: 从左到右
            for (int j = 0; j < N; j++) sum += m[i][j];
        } else {
            // 奇数行: 从右到左
            for (int j = N - 1; j >= 0; j--) sum += m[i][j];
        }
    }
    return sum;
}

// ==========================================
// 8. 分块矩阵乘法 (2x2 块)
// ==========================================
void mat_mul_tiled(int32_t a[N][N], int32_t b[N][N], int32_t c[N][N]) {
    int block = 4;
    for (int i = 0; i < N; i += block) {
        for (int j = 0; j < N; j += block) {
            for (int k = 0; k < N; k += block) {
                // 块内乘法
                for (int ii = i; ii < i + block; ii++) {
                    for (int jj = j; jj < j + block; jj++) {
                        int32_t sum = 0;
                        for (int kk = k; kk < k + block; kk++) {
                            sum += a[ii][kk] * b[kk][jj];
                        }
                        c[ii][jj] += sum;  // 累加到已有值
                    }
                }
            }
        }
    }
}

// ==========================================
// 主测试
// ==========================================
int main() {
    int passed = 1;

    // --- 测试 1: 矩阵转置 ---
    mat_init(mat);
    for (int i = 0; i < N; i++)
        for (int j = 0; j < N; j++)
            mat_t[i][j] = 0;
    mat_transpose(mat, mat_t);
    // 验证: mat_t[j][i] == mat[i][j]
    for (int i = 0; i < N; i++) {
        for (int j = 0; j < N; j++) {
            if (mat_t[j][i] != mat[i][j]) { passed = 0; break; }
        }
    }

    // --- 测试 2: 原地转置 ---
    mat_init(mat);
    mat_transpose_inplace(mat);
    // 验证对称性: mat[i][j] == 原 mat[j][i]
    for (int i = 0; i < N; i++) {
        for (int j = 0; j < N; j++) {
            if (mat[i][j] != j * N + i + 1) { passed = 0; break; }
        }
    }

    // --- 测试 3: 行优先 vs 列优先 ---
    mat_init(mat);
    int32_t rs = row_sum(mat);
    int32_t cs = col_sum(mat);
    if (rs != cs) passed = 0;  // 总和应该相同
    // 期望总和: 1+2+...+256 = 256*257/2 = 32896
    if (rs != 32896) passed = 0;

    // --- 测试 4: 锯齿形访问 ---
    int32_t zs = zigzag_sum(mat);
    if (zs != 32896) passed = 0;

    // --- 测试 5: 矩阵乘法 ---
    // 用两个不同的已知矩阵
    int32_t a[N][N], b[N][N], c[N][N];
    for (int i = 0; i < N; i++) {
        for (int j = 0; j < N; j++) {
            a[i][j] = i + j;
            b[i][j] = (i == j) ? 1 : 0;  // 单位矩阵
            c[i][j] = 0;
        }
    }
    mat_mul(a, b, c);
    // 乘以单位矩阵应该得到自己
    for (int i = 0; i < N; i++) {
        for (int j = 0; j < N; j++) {
            if (c[i][j] != a[i][j]) { passed = 0; break; }
        }
    }

    // --- 测试 6: 分块矩阵乘法 ---
    // 两个上三角矩阵相乘
    for (int i = 0; i < N; i++) {
        for (int j = 0; j < N; j++) {
            a[i][j] = (i <= j) ? 1 : 0;  // 上三角全 1
            b[i][j] = (i <= j) ? 1 : 0;
            c[i][j] = 0;
        }
    }
    mat_mul_tiled(a, b, c);
    // 上三角 * 上三角: c[i][j] = min(N-max(i,j), 0)... 
    // 实际上 c[i][j] = N - j (当 i<=j)
    for (int i = 0; i < N; i++) {
        for (int j = 0; j < N; j++) {
            if (i <= j) {
                if (c[i][j] != j - i + 1) { passed = 0; break; }
            } else {
                if (c[i][j] != 0) { passed = 0; break; }
            }
        }
    }

    // --- 结果 ---
    return (passed) ? 0 : 1;
}

#pragma GCC pop_options
