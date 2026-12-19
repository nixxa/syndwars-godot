#ifndef SYNDWARS_BINARY_READER_H
#define SYNDWARS_BINARY_READER_H

#include <cstddef>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <string>
#include <vector>

namespace syndwars {

/**
 * Bounds-checked little-endian binary reader over an in-memory byte buffer.
 */
class BinaryReader {
public:
    BinaryReader(const uint8_t *data, size_t size)
        : data_(data), size_(size), pos_(0) {}

    explicit BinaryReader(const std::vector<uint8_t> &buf)
        : data_(buf.empty() ? nullptr : buf.data()), size_(buf.size()), pos_(0) {}

    size_t position() const { return pos_; }
    size_t size() const { return size_; }
    size_t remaining() const { return pos_ <= size_ ? (size_ - pos_) : 0; }

    bool seek(size_t offset) {
        if (offset > size_) {
            return false;
        }
        pos_ = offset;
        return true;
    }

    bool skip(size_t count) {
        if (count > remaining()) {
            return false;
        }
        pos_ += count;
        return true;
    }

    bool read_u8(uint8_t &out) {
        if (remaining() < 1) {
            return false;
        }
        out = data_[pos_++];
        return true;
    }

    bool read_i8(int8_t &out) {
        uint8_t v = 0;
        if (!read_u8(v)) {
            return false;
        }
        out = static_cast<int8_t>(v);
        return true;
    }

    bool read_u16(uint16_t &out) {
        if (remaining() < 2) {
            return false;
        }
        out = static_cast<uint16_t>(data_[pos_])
            | (static_cast<uint16_t>(data_[pos_ + 1]) << 8);
        pos_ += 2;
        return true;
    }

    bool read_i16(int16_t &out) {
        uint16_t v = 0;
        if (!read_u16(v)) {
            return false;
        }
        out = static_cast<int16_t>(v);
        return true;
    }

    bool read_u32(uint32_t &out) {
        if (remaining() < 4) {
            return false;
        }
        out = static_cast<uint32_t>(data_[pos_])
            | (static_cast<uint32_t>(data_[pos_ + 1]) << 8)
            | (static_cast<uint32_t>(data_[pos_ + 2]) << 16)
            | (static_cast<uint32_t>(data_[pos_ + 3]) << 24);
        pos_ += 4;
        return true;
    }

    bool read_i32(int32_t &out) {
        uint32_t v = 0;
        if (!read_u32(v)) {
            return false;
        }
        out = static_cast<int32_t>(v);
        return true;
    }

    bool read_bytes(uint8_t *dst, size_t count) {
        if (count > remaining()) {
            return false;
        }
        if (count > 0 && dst != nullptr) {
            std::memcpy(dst, data_ + pos_, count);
        }
        pos_ += count;
        return true;
    }

private:
    const uint8_t *data_;
    size_t size_;
    size_t pos_;
};

/**
 * Reads an entire binary file into memory with explicit error reporting.
 */
inline bool read_file_bytes(const std::string &path, std::vector<uint8_t> &out, std::string &error) {
    std::ifstream file(path, std::ios::binary | std::ios::ate);
    if (!file.is_open()) {
        error = "Failed to open file: " + path;
        return false;
    }

    const std::streamsize raw_size = file.tellg();
    if (raw_size < 0) {
        error = "Failed to determine file size: " + path;
        return false;
    }

    const size_t byte_size = static_cast<size_t>(raw_size);
    out.resize(byte_size);
    file.seekg(0, std::ios::beg);

    if (byte_size > 0 && !file.read(reinterpret_cast<char *>(out.data()), raw_size)) {
        out.clear();
        error = "Failed to read file bytes: " + path;
        return false;
    }

    error.clear();
    return true;
}

} // namespace syndwars

#endif // SYNDWARS_BINARY_READER_H
