#pragma once

#import <UIKit/UIKit.h>
#include "buffer/GPUIBuffer.h"

NS_ASSUME_NONNULL_BEGIN

// Xcode 链接的 MoonBit 应用入口。只有 Swift 宿主调用它。
int gpui_moon_main(int argc, char * _Nullable * _Nonnull argv);

@interface GPUIViewController : UIViewController
@end

// 与 channel.mbt 约定的消息方向。回调和入口都在主线程运行。
typedef NS_ENUM(int32_t, GPUIRequest) {
  GPUIRequestBinary, GPUIRequestMethod, GPUIRequestListen, GPUIRequestCancel,
  GPUIRequestReply, GPUIRequestFailure
};
typedef NS_ENUM(int32_t, GPUIDelivery) {
  GPUIDeliverySuccess, GPUIDeliveryFailure, GPUIDeliveryEvent, GPUIDeliveryEnd,
  GPUIDeliveryMessage
};
void gpui_ios_bind(void (^send)(GPUIRequest, int64_t, NSString *, NSString *, NSData *),
                   void (^active)(BOOL));
void gpui_ios_deliver(GPUIDelivery kind, int64_t token, NSString *name, NSString *message, NSData *payload);

NS_ASSUME_NONNULL_END
