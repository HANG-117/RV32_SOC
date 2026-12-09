// ==============================================================================
// test_prime.c - 质数与数论算法测试
// 测试重点：取模运算 (REM/REMU)、除法密集、循环+分支密集、
//          乘加混合、位测试、大循环体
// ==============================================================================

#include <stdint.h>

#pragma GCC push_options
#pragma GCC optimize ("O0")

// ==========================================
// 1. 质数判定 (试除法)
// ==========================================
int is_prime(int n) {
    if (n <= 1) return 0;
    if (n <= 3) return 1;
    if (n % 2 == 0 || n % 3 == 0) return 0;

    // 6k ± 1 优化
    for (int i = 5; i * i <= n; i += 6) {
        if (n % i == 0 || n % (i + 2) == 0) return 0;
    }
    return 1;
}

int test_prime_check() {
    if (!is_prime(2))    return 0;
    if (!is_prime(3))    return 0;
    if ( is_prime(4))    return 0;  // 4 不是质数
    if (!is_prime(17))   return 0;
    if (!is_prime(97))   return 0;
    if ( is_prime(100))  return 0;
    if (!is_prime(997))  return 0;
    if ( is_prime(999))  return 0;  // 999 = 27*37
    if (!is_prime(7919)) return 0;  // 第 1000 个质数

    return 1;
}

// ==========================================
// 2. 前 N 个质数之和
// ==========================================
int test_prime_sum() {
    int count = 0;
    int sum = 0;
    int n = 2;

    // 找前 20 个质数
    while (count < 20) {
        if (is_prime(n)) {
            sum += n;
            count++;
        }
        n++;
    }

    // 前 20 个质数: 2,3,5,7,11,13,17,19,23,29,31,37,41,43,47,53,59,61,67,71
    // 和 = 639
    if (sum != 639) return 0;

    return 1;
}

// ==========================================
// 3. 欧几里得算法 (最大公约数 GCD)
// ==========================================
int gcd(int a, int b) {
    while (b != 0) {
        int t = b;
        b = a % b;
        a = t;
    }
    return a;
}

int test_gcd() {
    if (gcd(48, 18) != 6)    return 0;
    if (gcd(17, 13) != 1)    return 0;
    if (gcd(100, 0) != 100)  return 0;
    if (gcd(0, 100) != 100)  return 0;
    if (gcd(0, 0) != 0)      return 0;
    if (gcd(270, 192) != 6)  return 0;

    // 互质测试
    int coprime_count = 0;
    for (int i = 1; i <= 10; i++) {
        if (gcd(i, 10) == 1) coprime_count++;
    }
    // 与 10 互质的数: 1,3,7,9 = 4 个
    if (coprime_count != 4) return 0;

    return 1;
}

// ==========================================
// 4. 最小公倍数 LCM
// ==========================================
int lcm(int a, int b) {
    if (a == 0 || b == 0) return 0;
    return (a / gcd(a, b)) * b;  // 先除后乘防溢出
}

int test_lcm() {
    if (lcm(4, 6) != 12)   return 0;
    if (lcm(12, 18) != 36) return 0;
    if (lcm(7, 11) != 77)  return 0;
    if (lcm(1, 100) != 100) return 0;
    if (lcm(0, 5) != 0)    return 0;

    return 1;
}

// ==========================================
// 5. 快速幂 (模重复平方)
// ==========================================
int32_t fast_pow(int32_t base, int exp) {
    int32_t result = 1;
    while (exp > 0) {
        if (exp & 1) {
            result *= base;
        }
        base *= base;
        exp >>= 1;
    }
    return result;
}

int test_fast_pow() {
    if (fast_pow(2, 0) != 1)     return 0;
    if (fast_pow(2, 10) != 1024) return 0;
    if (fast_pow(3, 5) != 243)   return 0;
    if (fast_pow(5, 3) != 125)   return 0;
    if (fast_pow(7, 4) != 2401)  return 0;

    return 1;
}

// ==========================================
// 6. 阶乘 (带溢出检查)
// ==========================================
int test_factorial() {
    int32_t fact = 1;

    // 0! = 1
    if (fact != 1) return 0;

    // 1! = 1
    // (fact 已经是 1)

    // 5! = 120
    fact = 1;
    for (int i = 2; i <= 5; i++) fact *= i;
    if (fact != 120) return 0;

    // 10! = 3628800
    fact = 1;
    for (int i = 2; i <= 10; i++) fact *= i;
    if (fact != 3628800) return 0;

    return 1;
}

// ==========================================
// 7. 完全数检测
// ==========================================
int is_perfect(int n) {
    if (n <= 1) return 0;
    int sum = 1;  // 1 总是真因子
    for (int i = 2; i * i <= n; i++) {
        if (n % i == 0) {
            sum += i;
            if (i != n / i) {
                sum += n / i;
            }
        }
    }
    return sum == n;
}

int test_perfect() {
    if (!is_perfect(6))   return 0;  // 1+2+3 = 6
    if (!is_perfect(28))  return 0;  // 1+2+4+7+14 = 28
    if (!is_perfect(496)) return 0;
    if ( is_perfect(12))  return 0;  // 1+2+3+4+6 = 16, 不是 12
    if ( is_perfect(100)) return 0;

    return 1;
}

// ==========================================
// 主函数
// ==========================================
int main() {
    int passed = 1;

    if (!test_prime_check()) passed = 0;
    if (!test_prime_sum())   passed = 0;
    if (!test_gcd())         passed = 0;
    if (!test_lcm())         passed = 0;
    if (!test_fast_pow())    passed = 0;
    if (!test_factorial())   passed = 0;
    if (!test_perfect())     passed = 0;

    return (passed) ? 0 : 1;
}

#pragma GCC pop_options
