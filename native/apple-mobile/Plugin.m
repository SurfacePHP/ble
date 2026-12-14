#import "SurfaceApplePlugin.h"
#import <CoreBluetooth/CoreBluetooth.h>

@interface SurfaceBluetooth : NSObject <CBCentralManagerDelegate, CBPeripheralDelegate>
@property(nonatomic, strong) CBCentralManager *central;
@property(nonatomic, strong) CBPeripheral *peer;
@property(nonatomic, strong) NSMutableDictionary *devices;
@property(nonatomic, copy) SurfaceCompletion pending;
@property(nonatomic, copy) NSString *operation;
@property(nonatomic, strong) CBUUID *service;
@property(nonatomic, strong) CBUUID *field;
@property(nonatomic, strong) CBCharacteristic *active;
@property(nonatomic, strong) NSData *bytes;
@property(nonatomic) NSUInteger generation;
@end

@implementation SurfaceBluetooth
- (void)finish:(id)value error:(NSString *)error {
    if (!self.pending) return;
    SurfaceCompletion callback = self.pending;
    self.pending = nil;
    self.operation = nil;
    self.bytes = nil;
    self.active = nil;
    self.devices = nil;
    ++self.generation;
    callback(value, error);
}
- (void)close {
    if (self.central.isScanning) [self.central stopScan];
    self.peer.delegate = nil;
    if (self.peer) [self.central cancelPeripheralConnection:self.peer];
    self.peer = nil;
    [self finish:nil error:@"Bluetooth disconnected"];
}
- (void)background:(NSNotification *)note { [self close]; }
- (void)centralManagerDidUpdateState:(CBCentralManager *)central {
    if (central.state == CBManagerStateUnknown || central.state == CBManagerStateResetting) return;
    if ([self.operation isEqualToString:@"authorize"])
        [self finish:@(CBCentralManager.authorization == CBManagerAuthorizationAllowedAlways) error:nil];
    if (central.state != CBManagerStatePoweredOn) [self close];
}
- (void)centralManager:(CBCentralManager *)central didDiscoverPeripheral:(CBPeripheral *)peer
     advertisementData:(NSDictionary *)data RSSI:(NSNumber *)rssi {
    NSString *address = peer.identifier.UUIDString;
    self.devices[address] = @{@"address":address, @"name":data[CBAdvertisementDataLocalNameKey] ?: peer.name ?: NSNull.null,
                              @"rssi":rssi, @"connectable":data[CBAdvertisementDataIsConnectable] ?: @NO};
}
- (void)centralManager:(CBCentralManager *)central didConnectPeripheral:(CBPeripheral *)peer {
    if (peer == self.peer && [self.operation isEqualToString:@"connect"]) [self finish:@YES error:nil];
}
- (void)centralManager:(CBCentralManager *)central didFailToConnectPeripheral:(CBPeripheral *)peer error:(NSError *)error {
    if (peer == self.peer) [self close];
}
- (void)centralManager:(CBCentralManager *)central didDisconnectPeripheral:(CBPeripheral *)peer error:(NSError *)error {
    if (peer == self.peer) [self close];
}
- (void)peripheral:(CBPeripheral *)peer didDiscoverServices:(NSError *)error {
    if (peer != self.peer || !self.pending) return;
    if (!error) for (CBService *service in peer.services) {
        if ([service.UUID isEqual:self.service]) {
            [peer discoverCharacteristics:@[self.field] forService:service]; return;
        }
    }
    [self finish:nil error:error.localizedDescription ?: @"Service not found"];
}
- (void)peripheral:(CBPeripheral *)peer didDiscoverCharacteristicsForService:(CBService *)service error:(NSError *)error {
    if (peer != self.peer || !self.pending) return;
    if (!error) for (CBCharacteristic *field in service.characteristics) {
        if (![field.UUID isEqual:self.field]) continue;
        self.active = field;
        if (self.bytes && (field.properties & CBCharacteristicPropertyWrite) &&
            self.bytes.length <= [peer maximumWriteValueLengthForType:CBCharacteristicWriteWithResponse]) {
            [peer writeValue:self.bytes forCharacteristic:field type:CBCharacteristicWriteWithResponse]; return;
        }
        if (!self.bytes && (field.properties & CBCharacteristicPropertyRead)) {
            [peer readValueForCharacteristic:field]; return;
        }
    }
    [self finish:nil error:error.localizedDescription ?: @"Unsupported characteristic or payload size"];
}
- (void)peripheral:(CBPeripheral *)peer didUpdateValueForCharacteristic:(CBCharacteristic *)field error:(NSError *)error {
    if (peer != self.peer || field != self.active || self.bytes) return;
    NSMutableArray *bytes = [NSMutableArray new];
    const uint8_t *data = field.value.bytes;
    for (NSUInteger i = 0; i < field.value.length; ++i) [bytes addObject:@(data[i])];
    [self finish:bytes error:error.localizedDescription];
}
- (void)peripheral:(CBPeripheral *)peer didWriteValueForCharacteristic:(CBCharacteristic *)field error:(NSError *)error {
    if (peer == self.peer && field == self.active && self.bytes) [self finish:@YES error:error.localizedDescription];
}
- (void)begin:(NSString *)op completion:(SurfaceCompletion)done seconds:(NSUInteger)seconds {
    self.pending = done;
    self.operation = op;
    NSUInteger ticket = ++self.generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, seconds * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (ticket != self.generation) return;
        if ([op isEqualToString:@"scan"]) {
            [self.central stopScan];
            [self finish:self.devices.allValues error:nil];
        } else {
            [self finish:nil error:@"Bluetooth request timed out"];
            [self close];
        }
    });
}
@end

static CBUUID *bluetoothUUID(id input) {
    if (![input isKindOfClass:NSString.class]) return nil;
    NSString *uuid = [[NSUUID alloc] initWithUUIDString:input].UUIDString;
    if (!uuid) return nil;
    if ([uuid hasSuffix:@"-0000-1000-8000-00805F9B34FB"]) {
        uuid = [uuid substringToIndex:8];
        if ([uuid hasPrefix:@"0000"]) uuid = [uuid substringFromIndex:4];
    }
    return [CBUUID UUIDWithString:uuid];
}

SURFACE_APPLE_PLUGIN(ble, ^(NSString *op, NSDictionary *args, SurfaceCompletion done) {
    static SurfaceBluetooth *ble;
    if (!ble) {
        ble = [SurfaceBluetooth new];
        [NSNotificationCenter.defaultCenter addObserver:ble selector:@selector(background:)
            name:UIApplicationDidEnterBackgroundNotification object:nil];
    }
    if ([op isEqualToString:@"available"]) {
        done(@(!TARGET_OS_SIMULATOR && ble.central.state != CBManagerStateUnsupported), nil); return;
    }
    if ([op isEqualToString:@"state"]) {
        done(ble.peer.state == CBPeripheralStateConnected ? @"connected" :
             ble.peer.state == CBPeripheralStateConnecting ? @"connecting" : @"disconnected", nil); return;
    }
    if ([op isEqualToString:@"disconnect"]) { [ble close]; done(@YES, nil); return; }
    if (ble.pending) { done(nil, @"Bluetooth operation pending"); return; }
    if ([op isEqualToString:@"authorize"]) {
        if (!ble.central) {
            [ble begin:op completion:done seconds:60];
            ble.central = [[CBCentralManager alloc] initWithDelegate:ble queue:dispatch_get_main_queue()
                options:@{CBCentralManagerOptionShowPowerAlertKey:@NO}];
        } else done(@(CBCentralManager.authorization == CBManagerAuthorizationAllowedAlways), nil);
        return;
    }
    if ([op isEqualToString:@"requestEnable"]) {
        if (ble.central.state == CBManagerStatePoweredOn) done(@YES, nil);
        else done(nil, @"Enable Bluetooth in iOS Settings");
        return;
    }
    if (ble.central.state != CBManagerStatePoweredOn) { done(nil, @"Authorize and enable Bluetooth first"); return; }
    if ([op isEqualToString:@"scan"]) {
        NSNumber *seconds = args[@"seconds"];
        if (![seconds isKindOfClass:NSNumber.class] || seconds.integerValue < 1 || seconds.integerValue > 30) {
            done(nil, @"Invalid scan duration"); return;
        }
        ble.devices = [NSMutableDictionary new];
        [ble begin:op completion:done seconds:seconds.integerValue];
        [ble.central scanForPeripheralsWithServices:nil options:nil];
        return;
    }
    if ([op isEqualToString:@"connect"]) {
        if (![args[@"address"] isKindOfClass:NSString.class] || ![args[@"wait"] isKindOfClass:NSNumber.class]) {
            done(nil, @"Invalid connection request"); return;
        }
        NSUUID *uuid = [[NSUUID alloc] initWithUUIDString:args[@"address"]];
        CBPeripheral *peer = uuid ? [ble.central retrievePeripheralsWithIdentifiers:@[uuid]].firstObject : nil;
        if (!peer || ble.peer) { done(nil, @"Scan first and disconnect any previous peripheral"); return; }
        ble.peer = peer;
        peer.delegate = ble;
        [ble.central connectPeripheral:peer options:nil];
        if ([args[@"wait"] boolValue]) [ble begin:op completion:done seconds:15];
        else done(@YES, nil);
        return;
    }
    if (ble.peer.state != CBPeripheralStateConnected) { done(nil, @"No connected device"); return; }
    if ([op isEqualToString:@"connectedName"]) { done(ble.peer.name, nil); return; }
    ble.service = bluetoothUUID(args[@"service"]);
    ble.field = bluetoothUUID(args[@"characteristic"]);
    if (!ble.service || !ble.field) { done(nil, @"Invalid GATT UUID"); return; }
    if ([op isEqualToString:@"write"]) {
        NSArray *bytes = args[@"bytes"];
        if (![bytes isKindOfClass:NSArray.class] || bytes.count > 512) { done(nil, @"Invalid payload"); return; }
        NSMutableData *data = [NSMutableData new];
        for (NSNumber *number in bytes) {
            if (![number isKindOfClass:NSNumber.class] || number.doubleValue != number.unsignedCharValue) {
                done(nil, @"Invalid byte"); return;
            }
            uint8_t value = number.unsignedCharValue;
            [data appendBytes:&value length:1];
        }
        ble.bytes = data;
    } else if (![op isEqualToString:@"read"]) { done(nil, @"Invalid GATT operation"); return; }
    [ble begin:op completion:done seconds:15];
    [ble.peer discoverServices:@[ble.service]];
})
