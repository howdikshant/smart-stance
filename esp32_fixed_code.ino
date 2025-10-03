#include <Wire.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#include <math.h>
#include "Kalman.h"

#define MPU1_ADDR 0x68
#define MPU2_ADDR 0x69

Kalman kalmanRoll1, kalmanPitch1;
Kalman kalmanRoll2, kalmanPitch2;

BLECharacteristic *imuChar;
BLEServer *pServer;

unsigned long timer = 0;
bool deviceConnected = false;

// UUIDs that match your Flutter app
#define SERVICE_UUID        "12345678-1234-1234-1234-1234567890ab"
#define CHARACTERISTIC_UUID "abcd1234-5678-90ab-cdef-1234567890ab"

class MyServerCallbacks: public BLEServerCallbacks {
    void onConnect(BLEServer* pServer) {
      deviceConnected = true;
      Serial.println("Device connected");
    };

    void onDisconnect(BLEServer* pServer) {
      deviceConnected = false;
      Serial.println("Device disconnected");
      // Restart advertising
      pServer->getAdvertising()->start();
    }
};

void setup() {
  Serial.begin(115200);
  Wire.begin(); // ESP32 default: SDA = 21, SCL = 22

  initMPU(MPU1_ADDR);
  initMPU(MPU2_ADDR);

  BLEDevice::init("Uprite");
  pServer = BLEDevice::createServer();
  pServer->setCallbacks(new MyServerCallbacks());
  
  BLEService *imuService = pServer->createService(SERVICE_UUID);
  imuChar = imuService->createCharacteristic(
                CHARACTERISTIC_UUID,
                BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY);
  imuChar->addDescriptor(new BLE2902());
  imuService->start();
  pServer->getAdvertising()->start();

  Serial.println("BLE server started. Waiting for connections...");

  delay(1000);

  int16_t ax, ay, az, gx, gy, gz;
  readMPU(MPU1_ADDR, ax, ay, az, gx, gy, gz);
  float roll = atan2(ay, az) * 180.0 / PI;
  float pitch = atan2(-ax, sqrt(ay * ay + az * az)) * 180.0 / PI;
  kalmanRoll1.setAngle(roll);
  kalmanPitch1.setAngle(pitch);

  readMPU(MPU2_ADDR, ax, ay, az, gx, gy, gz);
  roll = atan2(ay, az) * 180.0 / PI;
  pitch = atan2(-ax, sqrt(ay * ay + az * az)) * 180.0 / PI;
  kalmanRoll2.setAngle(roll);
  kalmanPitch2.setAngle(pitch);

  timer = millis();
}

void loop() {
  if (!deviceConnected) {
    delay(100);
    return;
  }

  int16_t ax1, ay1, az1, gx1, gy1, gz1;
  int16_t ax2, ay2, az2, gx2, gy2, gz2;

  readMPU(MPU1_ADDR, ax1, ay1, az1, gx1, gy1, gz1);
  readMPU(MPU2_ADDR, ax2, ay2, az2, gx2, gy2, gz2);

  float dt = (millis() - timer) / 1000.0;
  timer = millis();

  float gyroX1 = gx1 / 131.0, gyroY1 = gy1 / 131.0;
  float roll1Acc = atan2(ay1, az1) * 180.0 / PI;
  float pitch1Acc = atan2(-ax1, sqrt(ay1 * ay1 + az1 * az1)) * 180.0 / PI;
  float roll1 = kalmanRoll1.getAngle(roll1Acc, gyroX1, dt);
  float pitch1 = kalmanPitch1.getAngle(pitch1Acc, gyroY1, dt);
  float yaw1 = gz1 / 131.0;

  float gyroX2 = gx2 / 131.0, gyroY2 = gy2 / 131.0;
  float roll2Acc = atan2(ay2, az2) * 180.0 / PI;
  float pitch2Acc = atan2(-ax2, sqrt(ay2 * ay2 + az2 * az2)) * 180.0 / PI;
  float roll2 = kalmanRoll2.getAngle(roll2Acc, gyroX2, dt);
  float pitch2 = kalmanPitch2.getAngle(pitch2Acc, gyroY2, dt);
  float yaw2 = gz2 / 131.0;

  // Calculate differences (these are your x, y, z angles)
  float x = roll2 - roll1;  // X-axis difference
  float y = pitch2 - pitch1; // Y-axis difference  
  float z = yaw2 - yaw1;    // Z-axis difference
  
  // Simulate battery level (you can replace this with actual battery reading)
  int battery = 85; // Example: 85% battery

  // Format data to match Flutter app expectations: "x,y,z,battery"
  char buffer[50];
  snprintf(buffer, sizeof(buffer), "%.1f,%.1f,%.1f,%d", x, y, z, battery);
  
  Serial.print("Sending: ");
  Serial.println(buffer);
  
  imuChar->setValue((uint8_t*)buffer, strlen(buffer));
  imuChar->notify();

  delay(100); // Send data every 100ms (adjust as needed)
}

void initMPU(uint8_t addr) {
  Wire.beginTransmission(addr);
  Wire.write(0x6B); // PWR_MGMT_1
  Wire.write(0);
  Wire.endTransmission();
  
  // Additional MPU6050 initialization
  Wire.beginTransmission(addr);
  Wire.write(0x1A); // CONFIG
  Wire.write(0x06); // Set DLPF to 5Hz
  Wire.endTransmission();
  
  Wire.beginTransmission(addr);
  Wire.write(0x1B); // GYRO_CONFIG
  Wire.write(0x08); // Set gyro range to ±500°/s
  Wire.endTransmission();
  
  Wire.beginTransmission(addr);
  Wire.write(0x1C); // ACCEL_CONFIG
  Wire.write(0x08); // Set accel range to ±4g
  Wire.endTransmission();
}

void readMPU(uint8_t addr, int16_t &ax, int16_t &ay, int16_t &az,
             int16_t &gx, int16_t &gy, int16_t &gz) {
  Wire.beginTransmission(addr);
  Wire.write(0x3B);
  Wire.endTransmission(false);
  Wire.requestFrom(addr, 14);

  if (Wire.available() >= 14) {
    ax = Wire.read() << 8 | Wire.read();
    ay = Wire.read() << 8 | Wire.read();
    az = Wire.read() << 8 | Wire.read();
    Wire.read(); Wire.read(); // Skip temp
    gx = Wire.read() << 8 | Wire.read();
    gy = Wire.read() << 8 | Wire.read();
    gz = Wire.read() << 8 | Wire.read();
  } else {
    ax = ay = az = gx = gy = gz = 0;
  }
} 