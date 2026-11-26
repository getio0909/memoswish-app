#ifndef MEMOSWISH_AUDIO_SESSION_BRIDGE_H_
#define MEMOSWISH_AUDIO_SESSION_BRIDGE_H_

#include <windows.h>
#include <audioclient.h>
#include <audiopolicy.h>
#include <mmdeviceapi.h>
#include <wrl.h>
#include <flutter/binary_messenger.h>
#include <flutter/event_channel.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <cstdint>
#include <memory>
#include <string>
#include "audio_interruption_state.h"

// COM 回调只投递窗口消息，Flutter 通道始终由窗口线程访问。
class AudioSessionBridge {
 public:
  static constexpr UINT kNotification = WM_APP + 71;
  AudioSessionBridge(flutter::BinaryMessenger* messenger, HWND window);
  ~AudioSessionBridge();
  void Dispatch(WPARAM event, LPARAM generation);
 private:
  class Notifications;
  bool Start();
  bool BindSession();
  bool ReadMute();
  std::wstring CurrentEndpointId();
  flutter::EncodableValue Snapshot(const char* event = nullptr);
  void Stop();
  HWND window_;
  LPARAM generation_ = 0;
  int64_t epoch_ = 0;
  int64_t revision_ = 0;
  bool active_ = false;
  bool bound_ = false;
  const char* pending_event_ = nullptr;
  bool com_initialized_ = false;
  bool registered_ = false;
  bool session_registered_ = false;
  bool duck_registered_ = false;
  // 监听器退役或账号切换不能伪造通信结束。
  inline static AudioInterruptionState interruptions_;
  std::wstring endpoint_id_;
  Microsoft::WRL::ComPtr<Notifications> notifications_;
  Microsoft::WRL::ComPtr<IMMDeviceEnumerator> enumerator_;
  Microsoft::WRL::ComPtr<IAudioSessionManager2> manager_;
  Microsoft::WRL::ComPtr<IAudioSessionControl> session_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> sink_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> events_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> methods_;
};
#endif
