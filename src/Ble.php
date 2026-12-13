<?php

declare(strict_types=1);

namespace Surface\Ble;

use Surface\Native;
use Surface\NativeRequest;

final class Ble
{
    public static function available(): NativeRequest
    {
        return Native::request('ble', 'available');
    }

    public static function authorize(): NativeRequest
    {
        return Native::request('ble', 'authorize');
    }

    public static function requestEnable(): NativeRequest
    {
        return Native::request('ble', 'requestEnable');
    }

    public static function scan(int $seconds = 5): NativeRequest
    {
        if ($seconds < 1 || $seconds > 30) {
            throw new \InvalidArgumentException('Invalid scan arguments.');
        }
        return Native::request('ble', 'scan', compact('seconds'));
    }

    public static function connect(string $address, bool $wait = false): NativeRequest
    {
        if (!preg_match('/\A(?:[0-9a-f]{2}:){5}[0-9a-f]{2}\z/i', $address)) {
            throw new \InvalidArgumentException('Invalid connect arguments.');
        }
        return Native::request('ble', 'connect', compact('address', 'wait'));
    }

    public static function connectedName(): NativeRequest
    {
        return Native::request('ble', 'connectedName');
    }

    public static function state(): NativeRequest
    {
        return Native::request('ble', 'state');
    }

    public static function disconnect(): NativeRequest
    {
        return Native::request('ble', 'disconnect');
    }
}
