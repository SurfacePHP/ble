package dev.surfacephp.plugins.ble;

import android.app.Activity;
import android.content.Intent;
import dev.surfacephp.app.SurfacePlugin;
import java.util.function.Consumer;
import org.json.JSONException;
import org.json.JSONObject;
import android.bluetooth.*;
import android.bluetooth.le.*;
import android.os.Handler;
import android.os.Looper;
import android.content.pm.PackageManager;
import android.Manifest;
import java.util.LinkedHashMap;
import java.util.Locale;
import org.json.JSONArray;

public final class Ble implements SurfacePlugin {
    private static void reply(Consumer<JSONObject> done, Object value, String error) {
        try {
            JSONObject response = new JSONObject().put("ok", error == null);
            if (error != null) response.put("error", error);
            else response.put("value", value == null ? JSONObject.NULL : value);
            done.accept(response);
        } catch (JSONException invalid) {
            throw new IllegalStateException(invalid);
        }
    }

    @Override
    public void call(Activity a, String op, JSONObject p, Consumer<JSONObject> done) {
        try {
            BluetoothAdapter adapter = a.getSystemService(BluetoothManager.class).getAdapter();
            if ("available".equals(op)) {
                reply(done, adapter != null && a.getPackageManager().hasSystemFeature(PackageManager.FEATURE_BLUETOOTH_LE), null);
                return;
            }
            if ("state".equals(op)) {
                reply(done, state, null);
                return;
            }
            if (adapter == null) throw new IllegalStateException("Bluetooth unavailable");
            if ("authorize".equals(op)) {
                if (permission != null) throw new IllegalStateException("Permission request pending");
                if (a.checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED
                        && a.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED) {
                    reply(done, true, null);
                    return;
                }
                a.requestPermissions(new String[]{Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT}, CODE);
                permission = done;
            } else if ("requestEnable".equals(op)) {
                if (enable != null) throw new IllegalStateException("Enable request pending");
                if (adapter.isEnabled()) {
                    reply(done, true, null);
                    return;
                }
                a.startActivityForResult(new Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE), ENABLE);
                enable = done;
            } else if ("scan".equals(op)) {
                int seconds = p.getInt("seconds");
                if (seconds < 1 || seconds > 30 || scan != null) throw new IllegalStateException("Invalid duration or busy");
                BluetoothLeScanner scanner = adapter.getBluetoothLeScanner();
                if (scanner == null) throw new IllegalStateException("Bluetooth disabled");
                Discovery current = new Discovery(scanner, done);
                scanner.startScan(current);
                scan = current;
                ui.postDelayed(() -> current.finish(null), seconds * 1000L);
            } else if ("connect".equals(op)) {
                BluetoothDevice device = adapter.getRemoteDevice(p.getString("address").toUpperCase(Locale.ROOT));
                close();
                gatt = device.connectGatt(a.getApplicationContext(), false, new BluetoothGattCallback() {
                    @Override public void onConnectionStateChange(BluetoothGatt client, int status, int next) {
                        ui.post(() -> {
                            if (client != gatt) return;
                            if (status != BluetoothGatt.GATT_SUCCESS || next == BluetoothProfile.STATE_DISCONNECTED) close();
                            else if (next == BluetoothProfile.STATE_CONNECTED) state = "connected";
                        });
                    }
                }, BluetoothDevice.TRANSPORT_LE);
                if (gatt == null) throw new IllegalStateException("GATT unavailable");
                state = "connecting";
                reply(done, true, null);
            } else if ("disconnect".equals(op)) {
                close();
                reply(done, true, null);
            } else throw new IllegalArgumentException("Unknown operation");
        } catch (Exception error) {
            reply(done, null, error.toString());
        }
    }
    private static final int CODE = 0x5c32;
    private static final int ENABLE = 0x5c33;
    private Consumer<JSONObject> enable;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private Consumer<JSONObject> permission;
    private Discovery scan;
    private BluetoothGatt gatt;
    private String state = "disconnected";

    @Override public void onActivityResult(int code, int result, Intent data) {
        if (code != ENABLE || enable == null) return;
        Consumer<JSONObject> done = enable;
        enable = null;
        reply(done, result == Activity.RESULT_OK, null);
    }

    @Override public void onRequestPermissionsResult(int code, String[] permissions, int[] grants) {
        if (code != CODE || permission == null) return;
        reply(permission, grants.length == 2 && grants[0] == 0 && grants[1] == 0, null);
        permission = null;
    }

    private final class Discovery extends ScanCallback {
        final LinkedHashMap<String, JSONObject> devices = new LinkedHashMap<>();
        final BluetoothLeScanner scanner;
        final Consumer<JSONObject> done;

        Discovery(BluetoothLeScanner scanner, Consumer<JSONObject> done) {
            this.scanner = scanner;
            this.done = done;
        }

        @Override public void onScanResult(int type, ScanResult result) {
            if (scan != this || devices.size() >= 100) return;
            try {
                BluetoothDevice device = result.getDevice();
                devices.put(device.getAddress(), new JSONObject().put("address", device.getAddress())
                    .put("name", device.getName()).put("rssi", result.getRssi()));
            } catch (Exception e) {
                finish(e.toString());
            }
        }

        @Override public void onScanFailed(int code) { finish("BLE scan failed: " + code); }

        void finish(String error) {
            if (scan != this) return;
            scan = null;
            try { scanner.stopScan(this); } catch (SecurityException e) { error = e.toString(); }
            reply(done, new JSONArray(devices.values()), error);
        }
    }

    private void close() {
        BluetoothGatt client = gatt;
        gatt = null;
        state = "disconnected";
        if (client != null) client.close();
    }

    @Override public void onHostStopped() {
        if (scan != null) scan.finish("Scan interrupted");
        close();
    }
}
