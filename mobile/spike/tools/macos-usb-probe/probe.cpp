// Minimal macOS USB probe for a Sony body in PC Remote mode.
// It uses Compositor's IOKit PTP transport as a read-only reference and
// answers one question: does this Mac see the body and complete a PTP session?
#include "SonyUSBTransport.h"

#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

namespace {

uint16_t read16(const std::vector<uint8_t> &b, size_t o) {
    return static_cast<uint16_t>(b[o] | (b[o + 1] << 8));
}
uint32_t read32(const std::vector<uint8_t> &b, size_t o) {
    return static_cast<uint32_t>(b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24));
}
void append16(std::vector<uint8_t> &b, uint16_t v) {
    b.push_back(v & 0xff); b.push_back(v >> 8);
}
void append32(std::vector<uint8_t> &b, uint32_t v) {
    for (int i = 0; i < 4; ++i) b.push_back((v >> (8 * i)) & 0xff);
}

std::vector<uint8_t> command(uint16_t code, const std::vector<uint32_t> &params = {}) {
    std::vector<uint8_t> c;
    append32(c, static_cast<uint32_t>(12 + params.size() * 4));
    append16(c, 1);
    append16(c, code);
    append32(c, 0);
    for (uint32_t p : params) append32(c, p);
    return c;
}

std::string ptpString(const std::vector<uint8_t> &data, size_t &offset) {
    if (offset >= data.size()) return {};
    uint8_t count = data[offset++];
    if (count == 0) return {};
    std::string out;
    for (int i = 0; i < count - 1 && offset + 1 < data.size(); ++i) {
        uint16_t unit = read16(data, offset);
        offset += 2;
        if (unit == 0) break;
        if (unit < 0x80) out.push_back(static_cast<char>(unit));
        else out += "?";
    }
    return out;
}

bool transaction(void *handle, const char *label, uint16_t code,
                 const std::vector<uint32_t> &params,
                 std::vector<uint8_t> *dataOut, std::vector<uint8_t> *containerOut) {
    auto cmd = command(code, params);
    std::vector<uint8_t> data(16 * 1024 * 1024);
    std::vector<uint8_t> container(64 * 1024);
    size_t dataLength = data.size();
    size_t containerLength = container.size();
    int32_t result = CompositorSonyUSBPTPTransaction(
        handle, cmd.data(), cmd.size(), nullptr, 0,
        data.data(), &dataLength, container.data(), &containerLength, 8000);
    if (result != 0) {
        std::printf("%s: transport failed (%d)\n", label, result);
        return false;
    }
    data.resize(dataLength);
    container.resize(containerLength);
    uint16_t responseCode = container.size() >= 8 ? read16(container, 6) : 0;
    std::printf("%s: response 0x%04X data=%zu\n", label, responseCode, dataLength);
    if (dataOut) *dataOut = std::move(data);
    if (containerOut) *containerOut = std::move(container);
    return responseCode == 0x2001;
}

}  // namespace

int main() {
    CompositorSonyUSBInfo info{};
    if (!CompositorSonyUSBFind(0x054C, 0x0D97, &info)) {
        std::printf("not found: no Sony 0x054C:0x0D97 PTP interface (camera off, wrong USB mode, or cable to another host)\n");
        return 1;
    }
    std::printf("found Sony %04X:%04X interface=%u bulkIn=0x%02X bulkOut=0x%02X interrupt=0x%02X maxPacket=%u\n",
                info.vendorID, info.productID, info.interfaceNumber,
                info.bulkInPipe, info.bulkOutPipe, info.interruptInPipe, info.bulkInMaxPacket);

    void *handle = CompositorSonyUSBOpen(0x054C, 0x0D97, &info);
    if (!handle) {
        std::printf("open failed: interface is claimed by another process\n");
        return 2;
    }

    std::vector<uint8_t> deviceInfo;
    if (transaction(handle, "OpenSession", 0x1002, {1}, nullptr, nullptr) &&
        transaction(handle, "GetDeviceInfo", 0x1001, {}, &deviceInfo, nullptr)) {
        size_t o = 0;
        if (deviceInfo.size() >= 8) {
            o = 8;  // StandardVersion, VendorExtensionID, VendorExtensionVersion
            ptpString(deviceInfo, o);  // VendorExtensionDesc
        }
        if (deviceInfo.size() >= o + 2) o += 2;  // FunctionalMode
        for (int array = 0; array < 5 && o + 4 <= deviceInfo.size(); ++array) {
            uint32_t count = read32(deviceInfo, o);
            o += 4 + count * 2;
        }
        std::string manufacturer = ptpString(deviceInfo, o);
        std::string model = ptpString(deviceInfo, o);
        std::string version = ptpString(deviceInfo, o);
        std::string serial = ptpString(deviceInfo, o);
        std::printf("device: %s %s firmware %s serial %s\n",
                    manufacturer.c_str(), model.c_str(), version.c_str(), serial.c_str());

        std::vector<uint8_t> battery;
        if (transaction(handle, "GetDevicePropValue 0x5001", 0x1015, {0x5001}, &battery, nullptr)) {
            if (!battery.empty()) std::printf("battery: %u%%\n", battery[0]);
        }
    }

    CompositorSonyUSBClose(handle);
    return 0;
}
