#include "audio_session_bridge.h"
#include <flutter/event_stream_handler_functions.h>
#include <flutter/standard_method_codec.h>
#include <string>
using Microsoft::WRL::ComPtr;

namespace {
std::wstring DeviceId(IMMDevice* device) {
  LPWSTR id = nullptr;
  if (FAILED(device->GetId(&id))) return {};
  std::wstring result(id);
  CoTaskMemFree(id);
  return result;
}
}

class AudioSessionBridge::Notifications final
    : public Microsoft::WRL::RuntimeClass<
          Microsoft::WRL::RuntimeClassFlags<Microsoft::WRL::ClassicCom>,
          IMMNotificationClient, IAudioSessionEvents, IAudioVolumeDuckNotification> {
 public:
  Notifications(HWND window, LPARAM generation) : window_(window), generation_(generation) {}
  HRESULT Emit(WPARAM event) {
    PostMessage(window_, AudioSessionBridge::kNotification, event, generation_);
    return S_OK;
  }
  HRESULT STDMETHODCALLTYPE OnDefaultDeviceChanged(EDataFlow flow, ERole role, LPCWSTR) override { return flow == eRender && role == eConsole ? Emit(3) : S_OK; }
  HRESULT STDMETHODCALLTYPE OnDeviceStateChanged(LPCWSTR, DWORD) override { return Emit(3); }
  HRESULT STDMETHODCALLTYPE OnDeviceAdded(LPCWSTR) override { return Emit(3); }
  HRESULT STDMETHODCALLTYPE OnDeviceRemoved(LPCWSTR) override { return Emit(3); }
  HRESULT STDMETHODCALLTYPE OnPropertyValueChanged(LPCWSTR, const PROPERTYKEY) override { return S_OK; }
  HRESULT STDMETHODCALLTYPE OnDisplayNameChanged(LPCWSTR, LPCGUID) override { return S_OK; }
  HRESULT STDMETHODCALLTYPE OnIconPathChanged(LPCWSTR, LPCGUID) override { return S_OK; }
  HRESULT STDMETHODCALLTYPE OnSimpleVolumeChanged(float, BOOL muted, LPCGUID) override { return Emit(muted ? AudioInterruptionState::kMute : AudioInterruptionState::kUnmute); }
  HRESULT STDMETHODCALLTYPE OnChannelVolumeChanged(DWORD, float[], DWORD, LPCGUID) override { return S_OK; }
  HRESULT STDMETHODCALLTYPE OnGroupingParamChanged(LPCGUID, LPCGUID) override { return S_OK; }
  HRESULT STDMETHODCALLTYPE OnStateChanged(AudioSessionState state) override { return state == AudioSessionStateExpired ? Emit(4) : S_OK; }
  HRESULT STDMETHODCALLTYPE OnSessionDisconnected(AudioSessionDisconnectReason) override { return Emit(4); }
  HRESULT STDMETHODCALLTYPE OnVolumeDuckNotification(LPCWSTR, UINT32) override { return Emit(1); }
  HRESULT STDMETHODCALLTYPE OnVolumeUnduckNotification(LPCWSTR) override { return Emit(2); }
 private:
  HWND window_;
  LPARAM generation_;
};

AudioSessionBridge::AudioSessionBridge(flutter::BinaryMessenger* messenger, HWND window) : window_(window) {
  com_initialized_ = SUCCEEDED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED));
  events_ = std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
      messenger, "memoswish/audio_session/events", &flutter::StandardMethodCodec::GetInstance());
  events_->SetStreamHandler(std::make_unique<flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
      [this](const flutter::EncodableValue*, std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&& sink)
          -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
        sink_ = std::move(sink);
        pending_event_ = nullptr;
        if (!Start()) {
          // 保留已建立的事件通道，让显式 configure 重试后继续交付事件。
          sink_->Error(
              "audio_events_unavailable", "Windows audio events unavailable");
        }
        return nullptr;
      },
      [this](const flutter::EncodableValue*) -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
        Stop(); sink_.reset(); return nullptr;
      }));
  methods_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "memoswish/audio_session", &flutter::StandardMethodCodec::GetInstance());
  methods_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "configure") result->Success(flutter::EncodableValue(sink_ && (registered_ || Start())));
    else if (call.method_name() == "activate") {
      // 播放世代可以结束，监听器继续维护当前 endpoint 的权威原因集合。
      // 已绑定时不重新注册，避免通信 duck 尚未结束却丢掉其状态。
      active_ = sink_ && ((registered_ && bound_) || (Start() && bound_)) && ReadMute();
      ++epoch_;
      revision_ = 0;
      result->Success(Snapshot(pending_event_));
      pending_event_ = nullptr;
    }
    else if (call.method_name() == "deactivate") {
      active_ = false;
      result->Success();
    }
    else result->NotImplemented();
  });
}

bool AudioSessionBridge::Start() {
  Stop();
  notifications_ = Microsoft::WRL::Make<Notifications>(window_, ++generation_);
  if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&enumerator_)))) return false;
  if (FAILED(enumerator_->RegisterEndpointNotificationCallback(notifications_.Get()))) { Stop(); return false; }
  registered_ = true;
  // 没有默认设备时保留 endpoint 订阅，activate 仍拒绝，设备恢复后可重试。
  BindSession();
  return true;
}

bool AudioSessionBridge::BindSession() {
  bound_ = false;
  if (session_registered_) session_->UnregisterAudioSessionNotification(notifications_.Get());
  if (duck_registered_) manager_->UnregisterDuckNotification(notifications_.Get());
  session_registered_ = duck_registered_ = false;
  session_.Reset(); manager_.Reset();
  ComPtr<IMMDevice> device;
  if (!enumerator_ || FAILED(enumerator_->GetDefaultAudioEndpoint(eRender, eConsole, &device))) return false;
  if (FAILED(device->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr,
                             reinterpret_cast<void**>(manager_.GetAddressOf())))) return false;
  if (FAILED(manager_->GetAudioSessionControl(nullptr, 0, &session_))) return false;
  if (FAILED(session_->RegisterAudioSessionNotification(notifications_.Get()))) return false;
  session_registered_ = true;
  if (FAILED(manager_->RegisterDuckNotification(nullptr, notifications_.Get()))) return false;
  duck_registered_ = true;
  // 系统默认 duck 与应用暂停策略不叠加。
  ComPtr<IAudioSessionControl2> control;
  if (FAILED(session_.As(&control)) || FAILED(control->SetDuckingPreference(TRUE))) return false;
  if (!ReadMute()) return false;
  endpoint_id_ = DeviceId(device.Get());
  if (endpoint_id_.empty()) return false;
  bound_ = true;
  return true;
}

std::wstring AudioSessionBridge::CurrentEndpointId() {
  ComPtr<IMMDevice> device;
  DWORD state = 0;
  if (!enumerator_ || FAILED(enumerator_->GetDefaultAudioEndpoint(eRender, eConsole, &device)) ||
      FAILED(device->GetState(&state)) || state != DEVICE_STATE_ACTIVE) return {};
  return DeviceId(device.Get());
}

bool AudioSessionBridge::ReadMute() {
  // 初次注册和每次激活都读取当前 endpoint，不依赖尚在窗口队列中的 mute 通知。
  ComPtr<ISimpleAudioVolume> volume;
  BOOL muted = FALSE;
  if (FAILED(manager_->GetSimpleAudioVolume(nullptr, 0, &volume)) ||
      FAILED(volume->GetMute(&muted))) return false;
  interruptions_.Apply(muted ? AudioInterruptionState::kMute : AudioInterruptionState::kUnmute);
  return true;
}

flutter::EncodableValue AudioSessionBridge::Snapshot(const char* event) {
  flutter::EncodableList causes;
  if (active_ && interruptions_.muted()) causes.emplace_back(std::string("mute"));
  if (active_ && interruptions_.ducked()) {
    causes.emplace_back(std::string(interruptions_.duck_confirmed() ? "duck" : "unconfirmedDuck"));
  }
  flutter::EncodableMap state{
      {flutter::EncodableValue(std::string("epoch")), flutter::EncodableValue(epoch_)},
      {flutter::EncodableValue(std::string("revision")), flutter::EncodableValue(revision_)},
      {flutter::EncodableValue(std::string("granted")), flutter::EncodableValue(active_)},
      {flutter::EncodableValue(std::string("causes")), flutter::EncodableValue(causes)}};
  if (event) state.emplace(flutter::EncodableValue(std::string("event")),
                           flutter::EncodableValue(std::string(event)));
  return flutter::EncodableValue(state);
}

void AudioSessionBridge::Stop() {
  generation_++;
  bound_ = false;
  if (session_registered_) session_->UnregisterAudioSessionNotification(notifications_.Get());
  if (duck_registered_) manager_->UnregisterDuckNotification(notifications_.Get());
  if (registered_) enumerator_->UnregisterEndpointNotificationCallback(notifications_.Get());
  registered_ = session_registered_ = duck_registered_ = false;
  interruptions_.RegistrationEnded();
  endpoint_id_.clear();
  session_.Reset(); manager_.Reset(); enumerator_.Reset();
  // 注销完成后丢弃尚未交付的旧账号回调。
  MSG message;
  while (PeekMessage(&message, window_, kNotification, kNotification, PM_REMOVE)) {}
}

void AudioSessionBridge::Dispatch(WPARAM event, LPARAM generation) {
  if (!sink_ || !registered_ || generation != generation_) return;
  // endpoint 通知只是失效提示；无关设备及重复默认设备通知不能重建自身 session。
  if (event == 3 && CurrentEndpointId() == endpoint_id_) return;
  if (event == AudioInterruptionState::kDuck || event == AudioInterruptionState::kUnduck ||
      event == AudioInterruptionState::kMute || event == AudioInterruptionState::kUnmute) {
    // 每次发布完整原因集合；重叠开始和结束也不能丢掉单个原因。
    interruptions_.Apply(static_cast<int>(event));
  }
  if (event == 3 || event == 4) {
    const bool was_active = active_;
    if (!was_active) pending_event_ = event == 3 ? "noisy" : "permanentLoss";
    const bool registered = Start();
    active_ = was_active && registered && bound_;
    ++epoch_;
    revision_ = 0;
    if (!registered) sink_->Error("audio_events_unavailable", "Windows audio event registration failed");
  }
  ++revision_;
  // 路由切换同时替换系统原因并要求明确恢复，旧注册的窗口消息已由 generation 拒绝。
  if (active_ || event == 3 || event == 4) {
    sink_->Success(Snapshot(event == 3 ? "noisy" : event == 4 ? "permanentLoss" : nullptr));
  }
}

AudioSessionBridge::~AudioSessionBridge() {
  Stop(); sink_.reset();
  methods_->SetMethodCallHandler(nullptr);
  events_->SetStreamHandler(nullptr);
  if (com_initialized_) CoUninitialize();
}
