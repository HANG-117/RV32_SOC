// ==============================================================================
// test_graph.c - 图算法测试
// 测试重点：二维数组遍历、嵌套循环、条件分支密集、
//          指针数组、最小/最大值追踪、复杂控制流
// ==============================================================================

#include <stdint.h>

#pragma GCC push_options
#pragma GCC optimize ("O0")

#define V 8  // 顶点数
#define INF 99999

int32_t graph[V][V];
int32_t dist[V][V];
int32_t parent[V];
int32_t visited[V];
int32_t key[V];

// ==========================================
// 1. Floyd-Warshall 全源最短路径 (O(V^3))
// ==========================================
void floyd_warshall(int32_t g[V][V], int32_t d[V][V]) {
    // 初始化距离矩阵
    for (int i = 0; i < V; i++) {
        for (int j = 0; j < V; j++) {
            d[i][j] = g[i][j];
        }
    }

    // 三重循环核心
    for (int k = 0; k < V; k++) {
        for (int i = 0; i < V; i++) {
            for (int j = 0; j < V; j++) {
                if (d[i][k] != INF && d[k][j] != INF &&
                    d[i][k] + d[k][j] < d[i][j]) {
                    d[i][j] = d[i][k] + d[k][j];
                }
            }
        }
    }
}

// Floyd-Warshall 测试用的图
int32_t g_floyd[V][V];

void init_floyd_graph() {
    for (int i = 0; i < V; i++)
        for (int j = 0; j < V; j++)
            g_floyd[i][j] = INF;
    for (int i = 0; i < V; i++) g_floyd[i][i] = 0;
    g_floyd[0][1] = 3;  g_floyd[1][0] = 3;
    g_floyd[0][3] = 7;  g_floyd[3][0] = 7;
    g_floyd[1][2] = 2;  g_floyd[2][1] = 2;
    g_floyd[1][4] = 5;  g_floyd[4][1] = 5;
    g_floyd[2][3] = 1;  g_floyd[3][2] = 1;
    g_floyd[2][5] = 4;  g_floyd[5][2] = 4;
    g_floyd[3][4] = 2;  g_floyd[4][3] = 2;
    g_floyd[3][6] = 6;  g_floyd[6][3] = 6;
    g_floyd[4][5] = 3;  g_floyd[5][4] = 3;
    g_floyd[4][7] = 4;  g_floyd[7][4] = 4;
    g_floyd[5][6] = 1;  g_floyd[6][5] = 1;
    g_floyd[6][7] = 2;  g_floyd[7][6] = 2;
}

int test_floyd() {
    init_floyd_graph();
    floyd_warshall(g_floyd, dist);

    // 验证几个已知最短路径
    // 0 -> 2 的最短路径: 0-1-2 = 3+2 = 5
    if (dist[0][2] != 5) return 0;
    // 0 -> 7 的最短路径: 0-1-4-7 = 3+5+4 = 12
    if (dist[0][7] != 12) return 0;
    // 对角线应为 0
    if (dist[3][3] != 0) return 0;
    if (dist[5][5] != 0) return 0;
    // 对称性
    if (dist[2][0] != dist[0][2]) return 0;

    return 1;
}

// ==========================================
// 2. Prim 最小生成树 (O(V^2))
// ==========================================
int prim_mst(int32_t g[V][V]) {
    for (int i = 0; i < V; i++) {
        key[i] = INF;
        visited[i] = 0;
        parent[i] = -1;
    }

    key[0] = 0;

    for (int count = 0; count < V - 1; count++) {
        // 找最小 key 的未访问节点
        int min_key = INF;
        int u = -1;
        for (int v = 0; v < V; v++) {
            if (!visited[v] && key[v] < min_key) {
                min_key = key[v];
                u = v;
            }
        }

        if (u == -1) break;
        visited[u] = 1;

        // 更新邻居的 key
        for (int v = 0; v < V; v++) {
            if (g[u][v] != INF && !visited[v] && g[u][v] < key[v]) {
                parent[v] = u;
                key[v] = g[u][v];
            }
        }
    }

    // 计算 MST 总权重
    int total_weight = 0;
    for (int i = 1; i < V; i++) {
        if (parent[i] != -1) {
            total_weight += g[i][parent[i]];
        }
    }

    return total_weight;
}

// Prim 测试用的图
int32_t g_prim[V][V];

void init_prim_graph() {
    for (int i = 0; i < V; i++)
        for (int j = 0; j < V; j++)
            g_prim[i][j] = INF;
    for (int i = 0; i < V; i++) g_prim[i][i] = 0;
    g_prim[0][1] = 3;  g_prim[1][0] = 3;
    g_prim[0][3] = 7;  g_prim[3][0] = 7;
    g_prim[1][2] = 2;  g_prim[2][1] = 2;
    g_prim[1][4] = 5;  g_prim[4][1] = 5;
    g_prim[2][3] = 1;  g_prim[3][2] = 1;
    g_prim[2][5] = 4;  g_prim[5][2] = 4;
    g_prim[3][4] = 2;  g_prim[4][3] = 2;
    g_prim[3][6] = 6;  g_prim[6][3] = 6;
    g_prim[4][5] = 3;  g_prim[5][4] = 3;
    g_prim[4][7] = 4;  g_prim[7][4] = 4;
    g_prim[5][6] = 1;  g_prim[6][5] = 1;
    g_prim[6][7] = 2;  g_prim[7][6] = 2;
}

int test_prim() {
    init_prim_graph();
    int weight = prim_mst(g_prim);
    // 期望 MST 总权重 = 15
    // 边: 0-1(3), 1-2(2), 2-3(1), 3-4(2), 4-5(3), 5-6(1), 6-7(2)
    // 总 = 3+2+1+2+3+1+2 = 14

    // 重新检查: 0-3(7) 或 0-1-2-3 = 3+2+1=6, 所以 MST 边应为:
    // 0-1(3), 1-2(2), 2-3(1), 3-4(2), 4-5(3), 5-6(1), 6-7(2) = 14
    if (weight != 14) return 0;

    return 1;
}

// ==========================================
// 3. 邻接表 BFS 遍历 (模拟)
// ==========================================
// 用压缩邻接表表示 (每个顶点的邻居数量 + 邻居列表)
int32_t bfs_order[V];
int32_t bfs_queue[V];

void bfs(int start) {
    for (int i = 0; i < V; i++) {
        visited[i] = 0;
        bfs_order[i] = -1;
    }

    int front = 0, rear = 0;
    int order_idx = 0;

    visited[start] = 1;
    bfs_queue[rear++] = start;
    bfs_order[order_idx++] = start;

    while (front < rear) {
        int u = bfs_queue[front++];

        // 遍历 u 的所有邻居 (从邻接矩阵中找)
        for (int v = 0; v < V; v++) {
            if (graph[u][v] != 0 && graph[u][v] != INF && !visited[v]) {
                visited[v] = 1;
                bfs_queue[rear++] = v;
                bfs_order[order_idx++] = v;
            }
        }
    }
}

int test_bfs() {
    // 构建简单图 (邻接矩阵)
    for (int i = 0; i < V; i++)
        for (int j = 0; j < V; j++)
            graph[i][j] = INF;

    // 边: 0-1, 0-2, 1-3, 1-4, 2-5, 2-6, 3-7
    graph[0][1] = 1; graph[1][0] = 1;
    graph[0][2] = 1; graph[2][0] = 1;
    graph[1][3] = 1; graph[3][1] = 1;
    graph[1][4] = 1; graph[4][1] = 1;
    graph[2][5] = 1; graph[5][2] = 1;
    graph[2][6] = 1; graph[6][2] = 1;
    graph[3][7] = 1; graph[7][3] = 1;

    bfs(0);

    // BFS 从 0 开始: 0, 1, 2, 3, 4, 5, 6, 7
    int32_t expected[V] = { 0, 1, 2, 3, 4, 5, 6, 7 };
    for (int i = 0; i < V; i++) {
        if (bfs_order[i] != expected[i]) return 0;
    }

    return 1;
}

// ==========================================
// 主函数
// ==========================================
int main() {
    int passed = 1;

    if (!test_floyd()) passed = 0;
    if (!test_prim())  passed = 0;
    if (!test_bfs())   passed = 0;

    return (passed) ? 0 : 1;
}

#pragma GCC pop_options
