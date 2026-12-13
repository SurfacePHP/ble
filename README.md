# surfacephp/ble

Foreground Bluetooth LE discovery and GATT connection state. Call authorize before scan or connect. scan returns unique addresses, names and RSSI. connect initiates one connection; poll state for progress. Leaving the foreground releases resources. No characteristic I/O.

Android 13+ · MIT. Install from a private Composer repository and rebuild the app.
Each call returns a `Surface\NativeRequest`; handle errors and cancellation.

```php
use Surface\Ble\Ble;
```

- `Ble::available()`
- `Ble::authorize()`
- `Ble::requestEnable()` after authorization: returns true if Bluetooth is on, otherwise prompts the user and returns their decision.
- `Ble::scan(int $seconds = 5)` returns `address`, `rssi`, `connectable` and nullable `name` (Android alias, advertised local name or cached name). Some devices do not broadcast names.
- `Ble::connect(string $address, bool $wait = false)` with `wait: true` resolves on GATT connection and fails on cancellation, connection error or 15-second timeout.
- `Ble::connectedName()` reads the standard GAP Device Name on the selected connection. Returns null if absent, unreadable or timed out after five seconds. Optional `companyId` and `service` in scan results identify advertising data, not necessarily the device model.
- `Ble::state()`
- `Ble::disconnect()`
