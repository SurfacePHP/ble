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
- `Ble::scan(int $seconds = 5)`
- `Ble::connect(string $address)`
- `Ble::state()`
- `Ble::disconnect()`
