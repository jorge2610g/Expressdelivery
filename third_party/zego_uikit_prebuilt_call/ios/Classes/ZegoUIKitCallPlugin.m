#import "ZegoUIKitCallPlugin.h"

@implementation ZegoUIKitCallPlugin
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
  FlutterMethodChannel* channel = [FlutterMethodChannel
      methodChannelWithName:@"call_plugin"
            binaryMessenger:[registrar messenger]];
  ZegoUIKitCallPlugin* instance = [[ZegoUIKitCallPlugin alloc] init];
  instance.channel = channel;
  [registrar addMethodCallDelegate:instance channel:channel];
  
  // Express: aquí ZEGO pedía el permiso de avisos «provisional» (sin sonido ni
  // pantalla bloqueada) y se quedaba con los toques. El permiso lo pide la app
  // (`push_notifications_native.dart`) y los toques los reparte `AppDelegate`.
}

- (void)handleMethodCall:(FlutterMethodCall*)call result:(FlutterResult)result {
  if ([@"activeAudioByCallKit" isEqualToString:call.method]) {
    [self activeAudioByCallKit];
    result(nil);
  } else if ([@"showNormalNotification" isEqualToString:call.method]) {
    [self showNormalNotification:call.arguments result:result];
  } else if ([@"dismissNotification" isEqualToString:call.method]) {
    [self dismissNotification:call.arguments result:result];
  } else {
    result(FlutterMethodNotImplemented);
  }
}

- (void)showNormalNotification:(NSDictionary *)arguments result:(FlutterResult)result {
    NSString *title = arguments[@"title"];
    NSString *content = arguments[@"content"];
    NSString *notificationId = arguments[@"id"];

    UNMutableNotificationContent *notificationContent = [[UNMutableNotificationContent alloc] init];
    notificationContent.title = title;
    notificationContent.body = content;
    notificationContent.sound = [UNNotificationSound defaultSound];
    
    // 设置通知为持久性
    notificationContent.interruptionLevel = UNNotificationInterruptionLevelTimeSensitive;
    
    // 添加自定义数据
    notificationContent.userInfo = @{
        @"notificationId": notificationId ?: @"",
    };
    
    // 创建通知请求
    UNNotificationRequest *request = [UNNotificationRequest requestWithIdentifier:notificationId
                                                                      content:notificationContent
                                                                      trigger:nil];
    
    // 添加通知
    [[UNUserNotificationCenter currentNotificationCenter] addNotificationRequest:request withCompletionHandler:^(NSError * _Nullable error) {
        if (error) {
            NSLog(@"添加通知失败: %@", error);
            result(@(NO));
        } else {
            NSLog(@"添加通知成功");
            result(@(YES));
        }
    }];
}

- (void)activeAudioByCallKit {
    NSLog(@"activeAudioByCallKit");
    NSError *error = nil;
    AVAudioSession *audioSession = [AVAudioSession sharedInstance];
    [audioSession setCategory:AVAudioSessionCategoryPlayAndRecord error:&error];
    if (error) {
        NSLog(@"activeAudioByCallKit error: %@", error.localizedDescription);
    }

    error = nil;
    [audioSession setMode:AVAudioSessionModeVoiceChat error:&error];
    if (error) {
        NSLog(@"activeAudioByCallKit error: %@", error.localizedDescription);
    }

    error = nil;
    [audioSession setActive:YES withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:&error];
    if (error) {
        NSLog(@"activeAudioByCallKit error: %@", error.localizedDescription);
    }
}

- (void)dismissNotification:(NSDictionary *)arguments result:(FlutterResult)result {
    NSString *notificationId = arguments[@"notification_id"];
    if (!notificationId) {
        result(@(NO));
        return;
    }
    
    [[UNUserNotificationCenter currentNotificationCenter] removeDeliveredNotificationsWithIdentifiers:@[notificationId]];
    result(@(YES));
}

@end
