#include "OriginalExpoCrypto088.h"
#include "RNOH/TurboModule.h"
#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fcntl.h>
#include <string>
#include <unistd.h>
#include <vector>

namespace t3::harmony::original {
namespace {
namespace jsi = facebook::jsi;
constexpr auto kModuleName = "ExpoCrypto";

void fillSecureRandom(uint8_t* out, size_t len) {
  if (!out || len == 0) return;
  int fd = ::open("/dev/urandom", O_RDONLY);
  size_t off = 0;
  if (fd >= 0) {
    while (off < len) {
      ssize_t n = ::read(fd, out + off, len - off);
      if (n <= 0) break;
      off += static_cast<size_t>(n);
    }
    ::close(fd);
  }
  while (off < len) {
    uint64_t v = static_cast<uint64_t>(reinterpret_cast<uintptr_t>(out + off)) ^
                 (static_cast<uint64_t>(off) * 0x9E3779B97F4A7C15ULL);
    out[off++] = static_cast<uint8_t>((v >> 8) & 0xFFu);
  }
}

std::string toHex(const uint8_t* data, size_t len) {
  static constexpr char kHex[] = "0123456789abcdef";
  std::string out;
  out.reserve(len * 2);
  for (size_t i = 0; i < len; ++i) {
    out.push_back(kHex[(data[i] >> 4) & 0x0Fu]);
    out.push_back(kHex[data[i] & 0x0Fu]);
  }
  return out;
}

std::string toBase64(const uint8_t* data, size_t len) {
  static constexpr char kB64[] =
      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  std::string out;
  out.reserve(((len + 2) / 3) * 4);
  for (size_t i = 0; i < len; i += 3) {
    uint32_t v = static_cast<uint32_t>(data[i]) << 16;
    if (i + 1 < len) v |= static_cast<uint32_t>(data[i + 1]) << 8;
    if (i + 2 < len) v |= static_cast<uint32_t>(data[i + 2]);
    out.push_back(kB64[(v >> 18) & 0x3Fu]);
    out.push_back(kB64[(v >> 12) & 0x3Fu]);
    out.push_back(i + 1 < len ? kB64[(v >> 6) & 0x3Fu] : static_cast<char>(61));
    out.push_back(i + 2 < len ? kB64[v & 0x3Fu] : static_cast<char>(61));
  }
  return out;
}

inline uint32_t rotr32(uint32_t x, uint32_t n) { return (x >> n) | (x << (32 - n)); }
inline uint32_t rotl32(uint32_t x, uint32_t n) { return (x << n) | (x >> (32 - n)); }
inline uint64_t rotr64(uint64_t x, uint64_t n) { return (x >> n) | (x << (64 - n)); }

std::vector<uint8_t> hashMd5(const uint8_t* data, size_t len) {
  static constexpr uint32_t kS[64] = {
      7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
      5,  9, 14, 20, 5,  9, 14, 20, 5,  9, 14, 20, 5,  9, 14, 20,
      4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
      6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21};
  static constexpr uint32_t kK[64] = {
      0xd76aa478u, 0xe8c7b756u, 0x242070dbu, 0xc1bdceeeu, 0xf57c0fafu, 0x4787c62au, 0xa8304613u, 0xfd469501u,
      0x698098d8u, 0x8b44f7afu, 0xffff5bb1u, 0x895cd7beu, 0x6b901122u, 0xfd987193u, 0xa679438eu, 0x49b40821u,
      0xf61e2562u, 0xc040b340u, 0x265e5a51u, 0xe9b6c7aau, 0xd62f105du, 0x02441453u, 0xd8a1e681u, 0xe7d3fbc8u,
      0x21e1cde6u, 0xc33707d6u, 0xf4d50d87u, 0x455a14edu, 0xa9e3e905u, 0xfcefa3f8u, 0x676f02d9u, 0x8d2a4c8au,
      0xfffa3942u, 0x8771f681u, 0x6d9d6122u, 0xfde5380cu, 0xa4beea44u, 0x4bdecfa9u, 0xf6bb4b60u, 0xbebfbc70u,
      0x289b7ec6u, 0xeaa127fau, 0xd4ef3085u, 0x04881d05u, 0xd9d4d039u, 0xe6db99e5u, 0x1fa27cf8u, 0xc4ac5665u,
      0xf4292244u, 0x432aff97u, 0xab9423a7u, 0xfc93a039u, 0x655b59c3u, 0x8f0ccc92u, 0xffeff47du, 0x85845dd1u,
      0x6fa87e4fu, 0xfe2ce6e0u, 0xa3014314u, 0x4e0811a1u, 0xf7537e82u, 0xbd3af235u, 0x2ad7d2bbu, 0xeb86d391u};
  std::vector<uint8_t> msg(data, data + len);
  uint64_t bitLen = static_cast<uint64_t>(len) * 8ULL;
  msg.push_back(0x80u);
  while (msg.size() % 64 != 56) msg.push_back(0);
  for (int i = 0; i < 8; ++i) msg.push_back(static_cast<uint8_t>((bitLen >> (i * 8)) & 0xFFu));
  uint32_t a0 = 0x67452301u, b0 = 0xefcdab89u, c0 = 0x98badcfeu, d0 = 0x10325476u;
  for (size_t off = 0; off < msg.size(); off += 64) {
    uint32_t m[16];
    for (int i = 0; i < 16; ++i) {
      m[i] = static_cast<uint32_t>(msg[off + i * 4]) |
             (static_cast<uint32_t>(msg[off + i * 4 + 1]) << 8) |
             (static_cast<uint32_t>(msg[off + i * 4 + 2]) << 16) |
             (static_cast<uint32_t>(msg[off + i * 4 + 3]) << 24);
    }
    uint32_t A = a0, B = b0, C = c0, D = d0;
    for (int i = 0; i < 64; ++i) {
      uint32_t F, g;
      if (i < 16) { F = (B & C) | ((~B) & D); g = i; }
      else if (i < 32) { F = (D & B) | ((~D) & C); g = (5 * i + 1) % 16; }
      else if (i < 48) { F = B ^ C ^ D; g = (3 * i + 5) % 16; }
      else { F = C ^ (B | (~D)); g = (7 * i) % 16; }
      F = F + A + kK[i] + m[g];
      A = D; D = C; C = B; B = B + rotl32(F, kS[i]);
    }
    a0 += A; b0 += B; c0 += C; d0 += D;
  }
  std::vector<uint8_t> out(16);
  uint32_t st[4] = {a0, b0, c0, d0};
  for (int i = 0; i < 4; ++i) {
    out[i * 4] = static_cast<uint8_t>(st[i] & 0xFFu);
    out[i * 4 + 1] = static_cast<uint8_t>((st[i] >> 8) & 0xFFu);
    out[i * 4 + 2] = static_cast<uint8_t>((st[i] >> 16) & 0xFFu);
    out[i * 4 + 3] = static_cast<uint8_t>((st[i] >> 24) & 0xFFu);
  }
  return out;
}

std::vector<uint8_t> hashSha1(const uint8_t* data, size_t len) {
  std::vector<uint8_t> msg(data, data + len);
  uint64_t bitLen = static_cast<uint64_t>(len) * 8ULL;
  msg.push_back(0x80u);
  while (msg.size() % 64 != 56) msg.push_back(0);
  for (int i = 7; i >= 0; --i) msg.push_back(static_cast<uint8_t>((bitLen >> (i * 8)) & 0xFFu));
  uint32_t h0 = 0x67452301u, h1 = 0xEFCDAB89u, h2 = 0x98BADCFEu, h3 = 0x10325476u, h4 = 0xC3D2E1F0u;
  for (size_t off = 0; off < msg.size(); off += 64) {
    uint32_t w[80];
    for (int i = 0; i < 16; ++i) {
      w[i] = (static_cast<uint32_t>(msg[off + i * 4]) << 24) |
             (static_cast<uint32_t>(msg[off + i * 4 + 1]) << 16) |
             (static_cast<uint32_t>(msg[off + i * 4 + 2]) << 8) |
             static_cast<uint32_t>(msg[off + i * 4 + 3]);
    }
    for (int i = 16; i < 80; ++i) w[i] = rotl32(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    uint32_t a = h0, b = h1, c = h2, d = h3, e = h4;
    for (int i = 0; i < 80; ++i) {
      uint32_t f, k;
      if (i < 20) { f = (b & c) | ((~b) & d); k = 0x5A827999u; }
      else if (i < 40) { f = b ^ c ^ d; k = 0x6ED9EBA1u; }
      else if (i < 60) { f = (b & c) | (b & d) | (c & d); k = 0x8F1BBCDCu; }
      else { f = b ^ c ^ d; k = 0xCA62C1D6u; }
      uint32_t t = rotl32(a, 5) + f + e + k + w[i];
      e = d; d = c; c = rotl32(b, 30); b = a; a = t;
    }
    h0 += a; h1 += b; h2 += c; h3 += d; h4 += e;
  }
  std::vector<uint8_t> out(20);
  uint32_t st[5] = {h0, h1, h2, h3, h4};
  for (int i = 0; i < 5; ++i) {
    out[i * 4] = static_cast<uint8_t>((st[i] >> 24) & 0xFFu);
    out[i * 4 + 1] = static_cast<uint8_t>((st[i] >> 16) & 0xFFu);
    out[i * 4 + 2] = static_cast<uint8_t>((st[i] >> 8) & 0xFFu);
    out[i * 4 + 3] = static_cast<uint8_t>(st[i] & 0xFFu);
  }
  return out;
}

std::vector<uint8_t> hashSha256(const uint8_t* data, size_t len) {
  static constexpr uint32_t kK[64] = {
      0x428a2f98u, 0x71374491u, 0xb5c0fbcfu, 0xe9b5dba5u, 0x3956c25bu, 0x59f111f1u, 0x923f82a4u, 0xab1c5ed5u,
      0xd807aa98u, 0x12835b01u, 0x243185beu, 0x550c7dc3u, 0x72be5d74u, 0x80deb1feu, 0x9bdc06a7u, 0xc19bf174u,
      0xe49b69c1u, 0xefbe4786u, 0x0fc19dc6u, 0x240ca1ccu, 0x2de92c6fu, 0x4a7484aau, 0x5cb0a9dcu, 0x76f988dau,
      0x983e5152u, 0xa831c66du, 0xb00327c8u, 0xbf597fc7u, 0xc6e00bf3u, 0xd5a79147u, 0x06ca6351u, 0x14292967u,
      0x27b70a85u, 0x2e1b2138u, 0x4d2c6dfcu, 0x53380d13u, 0x650a7354u, 0x766a0abbu, 0x81c2c92eu, 0x92722c85u,
      0xa2bfe8a1u, 0xa81a664bu, 0xc24b8b70u, 0xc76c51a3u, 0xd192e819u, 0xd6990624u, 0xf40e3585u, 0x106aa070u,
      0x19a4c116u, 0x1e376c08u, 0x2748774cu, 0x34b0bcb5u, 0x391c0cb3u, 0x4ed8aa4au, 0x5b9cca4fu, 0x682e6ff3u,
      0x748f82eeu, 0x78a5636fu, 0x84c87814u, 0x8cc70208u, 0x90befffau, 0xa4506cebu, 0xbef9a3f7u, 0xc67178f2u};
  std::vector<uint8_t> msg(data, data + len);
  uint64_t bitLen = static_cast<uint64_t>(len) * 8ULL;
  msg.push_back(0x80u);
  while (msg.size() % 64 != 56) msg.push_back(0);
  for (int i = 7; i >= 0; --i) msg.push_back(static_cast<uint8_t>((bitLen >> (i * 8)) & 0xFFu));
  uint32_t h[8] = {0x6a09e667u, 0xbb67ae85u, 0x3c6ef372u, 0xa54ff53au,
                   0x510e527fu, 0x9b05688cu, 0x1f83d9abu, 0x5be0cd19u};
  for (size_t off = 0; off < msg.size(); off += 64) {
    uint32_t w[64];
    for (int i = 0; i < 16; ++i) {
      w[i] = (static_cast<uint32_t>(msg[off + i * 4]) << 24) |
             (static_cast<uint32_t>(msg[off + i * 4 + 1]) << 16) |
             (static_cast<uint32_t>(msg[off + i * 4 + 2]) << 8) |
             static_cast<uint32_t>(msg[off + i * 4 + 3]);
    }
    for (int i = 16; i < 64; ++i) {
      uint32_t s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3);
      uint32_t s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = w[i - 16] + s0 + w[i - 7] + s1;
    }
    uint32_t a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
    for (int i = 0; i < 64; ++i) {
      uint32_t S1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25);
      uint32_t ch = (e & f) ^ ((~e) & g);
      uint32_t t1 = hh + S1 + ch + kK[i] + w[i];
      uint32_t S0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22);
      uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
      uint32_t t2 = S0 + maj;
      hh = g; g = f; f = e; e = d + t1; d = c; c = b; b = a; a = t1 + t2;
    }
    h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e; h[5] += f; h[6] += g; h[7] += hh;
  }
  std::vector<uint8_t> out(32);
  for (int i = 0; i < 8; ++i) {
    out[i * 4] = static_cast<uint8_t>((h[i] >> 24) & 0xFFu);
    out[i * 4 + 1] = static_cast<uint8_t>((h[i] >> 16) & 0xFFu);
    out[i * 4 + 2] = static_cast<uint8_t>((h[i] >> 8) & 0xFFu);
    out[i * 4 + 3] = static_cast<uint8_t>(h[i] & 0xFFu);
  }
  return out;
}

std::vector<uint8_t> hashSha512Family(const uint8_t* data, size_t len, bool is384) {
  static constexpr uint64_t kK[80] = {
      0x428a2f98d728ae22ULL, 0x7137449123ef65cdULL, 0xb5c0fbcfec4d3b2fULL, 0xe9b5dba58189dbbcULL,
      0x3956c25bf348b538ULL, 0x59f111f1b605d019ULL, 0x923f82a4af194f9bULL, 0xab1c5ed5da6d8118ULL,
      0xd807aa98a3030242ULL, 0x12835b0145706fbeULL, 0x243185be4ee4b28cULL, 0x550c7dc3d5ffb4e2ULL,
      0x72be5d74f27b896fULL, 0x80deb1fe3b1696b1ULL, 0x9bdc06a725c71235ULL, 0xc19bf174cf692694ULL,
      0xe49b69c19ef14ad2ULL, 0xefbe4786384f25e3ULL, 0x0fc19dc68b8cd5b5ULL, 0x240ca1cc77ac9c65ULL,
      0x2de92c6f592b0275ULL, 0x4a7484aa6ea6e483ULL, 0x5cb0a9dcbd41fbd4ULL, 0x76f988da831153b5ULL,
      0x983e5152ee66dfabULL, 0xa831c66d2db43210ULL, 0xb00327c898fb213fULL, 0xbf597fc7beef0ee4ULL,
      0xc6e00bf33da88fc2ULL, 0xd5a79147930aa725ULL, 0x06ca6351e003826fULL, 0x142929670a0e6e70ULL,
      0x27b70a8546d22ffcULL, 0x2e1b21385c26c926ULL, 0x4d2c6dfc5ac42aedULL, 0x53380d139d95b3dfULL,
      0x650a73548baf63deULL, 0x766a0abb3c77b2a8ULL, 0x81c2c92e47edaee6ULL, 0x92722c851482353bULL,
      0xa2bfe8a14cf10364ULL, 0xa81a664bbc423001ULL, 0xc24b8b70d0f89791ULL, 0xc76c51a30654be30ULL,
      0xd192e819d6ef5218ULL, 0xd69906245565a910ULL, 0xf40e35855771202aULL, 0x106aa07032bbd1b8ULL,
      0x19a4c116b8d2d0c8ULL, 0x1e376c085141ab53ULL, 0x2748774cdf8eeb99ULL, 0x34b0bcb5e19b48a8ULL,
      0x391c0cb3c5c95a63ULL, 0x4ed8aa4ae3418acbULL, 0x5b9cca4f7763e373ULL, 0x682e6ff3d6b2b8a3ULL,
      0x748f82ee5defb2fcULL, 0x78a5636f43172f60ULL, 0x84c87814a1f0ab72ULL, 0x8cc702081a6439ecULL,
      0x90befffa23631e28ULL, 0xa4506cebde82bde9ULL, 0xbef9a3f7b2c67915ULL, 0xc67178f2e372532bULL,
      0xca273eceea26619cULL, 0xd186b8c721c0c207ULL, 0xeada7dd6cde0eb1eULL, 0xf57d4f7fee6ed178ULL,
      0x06f067aa72176fbaULL, 0x0a637dc5a2c898a6ULL, 0x113f9804bef90daeULL, 0x1b710b35131c471bULL,
      0x28db77f523047d84ULL, 0x32caab7b40c72493ULL, 0x3c9ebe0a15c9bebcULL, 0x431d67c49c100d4cULL,
      0x4cc5d4becb3e42b6ULL, 0x597f299cfc657e2aULL, 0x5fcb6fab3ad6faecULL, 0x6c44198c4a475817ULL};
  std::vector<uint8_t> msg(data, data + len);
  uint64_t bitLen = static_cast<uint64_t>(len) * 8ULL;
  msg.push_back(0x80u);
  while (msg.size() % 128 != 112) msg.push_back(0);
  for (int i = 0; i < 8; ++i) msg.push_back(0);
  for (int i = 7; i >= 0; --i) msg.push_back(static_cast<uint8_t>((bitLen >> (i * 8)) & 0xFFu));
  uint64_t h[8];
  if (is384) {
    h[0] = 0xcbbb9d5dc1059ed8ULL; h[1] = 0x629a292a367cd507ULL;
    h[2] = 0x9159015a3070dd17ULL; h[3] = 0x152fecd8f70e5939ULL;
    h[4] = 0x67332667ffc00b31ULL; h[5] = 0x8eb44a8768581511ULL;
    h[6] = 0xdb0c2e0d64f98fa7ULL; h[7] = 0x47b5481dbefa4fa4ULL;
  } else {
    h[0] = 0x6a09e667f3bcc908ULL; h[1] = 0xbb67ae8584caa73bULL;
    h[2] = 0x3c6ef372fe94f82bULL; h[3] = 0xa54ff53a5f1d36f1ULL;
    h[4] = 0x510e527fade682d1ULL; h[5] = 0x9b05688c2b3e6c1fULL;
    h[6] = 0x1f83d9abfb41bd6bULL; h[7] = 0x5be0cd19137e2179ULL;
  }
  for (size_t off = 0; off < msg.size(); off += 128) {
    uint64_t w[80];
    for (int i = 0; i < 16; ++i) {
      w[i] = 0;
      for (int j = 0; j < 8; ++j) w[i] = (w[i] << 8) | msg[off + i * 8 + j];
    }
    for (int i = 16; i < 80; ++i) {
      uint64_t s0 = rotr64(w[i - 15], 1) ^ rotr64(w[i - 15], 8) ^ (w[i - 15] >> 7);
      uint64_t s1 = rotr64(w[i - 2], 19) ^ rotr64(w[i - 2], 61) ^ (w[i - 2] >> 6);
      w[i] = w[i - 16] + s0 + w[i - 7] + s1;
    }
    uint64_t a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
    for (int i = 0; i < 80; ++i) {
      uint64_t S1 = rotr64(e, 14) ^ rotr64(e, 18) ^ rotr64(e, 41);
      uint64_t ch = (e & f) ^ ((~e) & g);
      uint64_t t1 = hh + S1 + ch + kK[i] + w[i];
      uint64_t S0 = rotr64(a, 28) ^ rotr64(a, 34) ^ rotr64(a, 39);
      uint64_t maj = (a & b) ^ (a & c) ^ (b & c);
      uint64_t t2 = S0 + maj;
      hh = g; g = f; f = e; e = d + t1; d = c; c = b; b = a; a = t1 + t2;
    }
    h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e; h[5] += f; h[6] += g; h[7] += hh;
  }
  size_t words = is384 ? 6 : 8;
  std::vector<uint8_t> out(words * 8);
  for (size_t i = 0; i < words; ++i) {
    for (int j = 0; j < 8; ++j) out[i * 8 + j] = static_cast<uint8_t>((h[i] >> ((7 - j) * 8)) & 0xFFu);
  }
  return out;
}

std::vector<uint8_t> computeDigest(const std::string& algo, const uint8_t* data, size_t len) {
  if (algo == "MD5" || algo == "md5") return hashMd5(data, len);
  if (algo == "SHA-1" || algo == "SHA1" || algo == "sha1") return hashSha1(data, len);
  if (algo == "SHA-384" || algo == "SHA384" || algo == "sha384") return hashSha512Family(data, len, true);
  if (algo == "SHA-512" || algo == "SHA512" || algo == "sha512") return hashSha512Family(data, len, false);
  return hashSha256(data, len);
}

bool extractBufferSlice(jsi::Runtime& rt, const jsi::Value& val, uint8_t*& ptr, size_t& len) {
  if (!val.isObject()) return false;
  auto obj = val.asObject(rt);
  if (obj.isArrayBuffer(rt)) {
    auto ab = obj.getArrayBuffer(rt);
    ptr = ab.data(rt);
    len = ab.size(rt);
    return true;
  }
  auto bufVal = obj.getProperty(rt, "buffer");
  if (!bufVal.isObject() || !bufVal.asObject(rt).isArrayBuffer(rt)) return false;
  auto ab = bufVal.asObject(rt).getArrayBuffer(rt);
  size_t byteOffset = 0;
  size_t byteLength = ab.size(rt);
  auto offVal = obj.getProperty(rt, "byteOffset");
  if (offVal.isNumber()) byteOffset = static_cast<size_t>(offVal.asNumber());
  auto lenVal = obj.getProperty(rt, "byteLength");
  if (lenVal.isNumber()) byteLength = static_cast<size_t>(lenVal.asNumber());
  if (byteOffset > ab.size(rt)) return false;
  byteLength = std::min(byteLength, ab.size(rt) - byteOffset);
  ptr = ab.data(rt) + byteOffset;
  len = byteLength;
  return true;
}

jsi::Value makeResolvedPromise(jsi::Runtime& rt, jsi::Value value) {
  auto promiseCtor = rt.global().getPropertyAsObject(rt, "Promise");
  auto resolveFn = promiseCtor.getPropertyAsFunction(rt, "resolve");
  return resolveFn.callWithThis(rt, promiseCtor, std::move(value));
}

class OriginalExpoCrypto final : public rnoh::TurboModule {
 public:
  explicit OriginalExpoCrypto(rnoh::ArkTSTurboModule::Context context)
      : TurboModule(std::move(context), kModuleName) {
    methodMap_["getRandomValues"] = {
        1, +[](jsi::Runtime& rt, facebook::react::TurboModule&, const jsi::Value* args, size_t count) -> jsi::Value {
          if (count < 1) return jsi::Value::undefined();
          uint8_t* ptr = nullptr;
          size_t len = 0;
          if (extractBufferSlice(rt, args[0], ptr, len)) fillSecureRandom(ptr, len);
          return jsi::Value(rt, args[0]);
        }};
    methodMap_["randomUUID"] = {
        0, +[](jsi::Runtime& rt, facebook::react::TurboModule&, const jsi::Value*, size_t) -> jsi::Value {
          uint8_t b[16];
          fillSecureRandom(b, sizeof(b));
          b[6] = static_cast<uint8_t>((b[6] & 0x0Fu) | 0x40u);
          b[8] = static_cast<uint8_t>((b[8] & 0x3Fu) | 0x80u);
          char buf[37];
          std::snprintf(buf, sizeof(buf),
                        "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
                        b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                        b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]);
          return jsi::String::createFromAscii(rt, buf, 36);
        }};
    methodMap_["digest"] = {
        3, +[](jsi::Runtime& rt, facebook::react::TurboModule&, const jsi::Value* args, size_t count) -> jsi::Value {
          if (count < 3 || !args[0].isString()) return jsi::Value::undefined();
          std::string algo = args[0].asString(rt).utf8(rt);
          uint8_t* outPtr = nullptr; size_t outLen = 0;
          uint8_t* inPtr = nullptr; size_t inLen = 0;
          if (!extractBufferSlice(rt, args[1], outPtr, outLen)) return jsi::Value::undefined();
          if (!extractBufferSlice(rt, args[2], inPtr, inLen)) { inPtr = nullptr; inLen = 0; }
          auto d = computeDigest(algo, inPtr, inLen);
          size_t copyLen = std::min(outLen, d.size());
          if (copyLen > 0) std::memcpy(outPtr, d.data(), copyLen);
          return jsi::Value::undefined();
        }};
    methodMap_["digestStringAsync"] = {
        3, +[](jsi::Runtime& rt, facebook::react::TurboModule&, const jsi::Value* args, size_t count) -> jsi::Value {
          std::string algo = (count >= 1 && args[0].isString()) ? args[0].asString(rt).utf8(rt) : "SHA-256";
          std::string input = (count >= 2 && args[1].isString()) ? args[1].asString(rt).utf8(rt) : "";
          std::string encoding = "hex";
          if (count >= 3 && args[2].isObject()) {
            auto encVal = args[2].asObject(rt).getProperty(rt, "encoding");
            if (encVal.isString()) encoding = encVal.asString(rt).utf8(rt);
          }
          auto d = computeDigest(algo, reinterpret_cast<const uint8_t*>(input.data()), input.size());
          std::string encoded = (encoding == "base64") ? toBase64(d.data(), d.size()) : toHex(d.data(), d.size());
          return makeResolvedPromise(rt, jsi::String::createFromUtf8(rt, encoded));
        }};
    methodMap_["getRandomBase64String"] = {
        1, +[](jsi::Runtime& rt, facebook::react::TurboModule&, const jsi::Value* args, size_t count) -> jsi::Value {
          size_t n = (count >= 1 && args[0].isNumber() && args[0].asNumber() > 0)
                         ? std::min<size_t>(1024, static_cast<size_t>(args[0].asNumber())) : 0;
          std::vector<uint8_t> buf(n);
          fillSecureRandom(buf.data(), buf.size());
          return jsi::String::createFromUtf8(rt, toBase64(buf.data(), buf.size()));
        }};
    methodMap_["getRandomBase64StringAsync"] = {
        1, +[](jsi::Runtime& rt, facebook::react::TurboModule&, const jsi::Value* args, size_t count) -> jsi::Value {
          size_t n = (count >= 1 && args[0].isNumber() && args[0].asNumber() > 0)
                         ? std::min<size_t>(1024, static_cast<size_t>(args[0].asNumber())) : 0;
          std::vector<uint8_t> buf(n);
          fillSecureRandom(buf.data(), buf.size());
          return makeResolvedPromise(rt, jsi::String::createFromUtf8(rt, toBase64(buf.data(), buf.size())));
        }};
  }
};

class OriginalExpoCryptoFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kModuleName) return nullptr;
    return std::make_shared<OriginalExpoCrypto>(std::move(context));
  }
};

class OriginalExpoCryptoPackage final : public rnoh::Package {
 public:
  explicit OriginalExpoCryptoPackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoCryptoFactory>();
  }
};
}  // namespace

rnoh::Package::Shared makeOriginalExpoCrypto088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoCryptoPackage>(std::move(context));
}
}  // namespace t3::harmony::original
