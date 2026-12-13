# surfacephp/ble

Foreground Bluetooth LE discovery and GATT characteristic I/O. Call authorize before scan or connect. scan returns unique addresses, names and RSSI. connect initiates one connection; poll state for progress. Leaving the foreground releases resources.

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
- `Ble::read(string $service, string $characteristic)` resolves to a list of unsigned bytes.
- `Ble::write(string $service, string $characteristic, array $bytes)` takes up to 512 unsigned bytes and resolves to true on GATT acknowledgement. Requires a characteristic supporting write with response. Device and MTU limits may be smaller.

Use full UUIDs, connect with `wait: true`, then run one operation at a time.
For example, `Ble::read('00001800-0000-1000-8000-00805f9b34fb', '00002a00-0000-1000-8000-00805f9b34fb')`
reads the GAP name as bytes. Reconnect after a timeout; closing the link prevents
late Android callbacks from completing a later request.
