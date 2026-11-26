#ifndef MEMOSWISH_AUDIO_INTERRUPTION_STATE_H_
#define MEMOSWISH_AUDIO_INTERRUPTION_STATE_H_

// 只在窗口线程更新；COM 回调投递各自原因，不直接修改聚合状态。
class AudioInterruptionState {
 public:
  enum Event { kNone = 0, kDuck = 1, kUnduck = 2, kMute = 5, kUnmute = 6 };

  bool muted() const { return muted_; }
  bool ducked() const { return ducked_; }
  bool duck_confirmed() const { return duck_confirmed_; }
  bool interrupted() const { return muted_ || ducked_; }

  // 通信原因属于进程；注销只能降低可信度，只有 unduck 能清除它。
  void RegistrationEnded() {
    muted_ = false;
    duck_confirmed_ = false;
  }

  int Apply(int event) {
    const bool before = interrupted();
    switch (event) {
      case kMute: muted_ = true; break;
      case kUnmute: muted_ = false; break;
      case kDuck: ducked_ = duck_confirmed_ = true; break;
      case kUnduck: ducked_ = duck_confirmed_ = false; break;
      default: return kNone;
    }
    const bool after = interrupted();
    return before == after ? kNone : after ? kDuck : kUnduck;
  }

 private:
  bool muted_ = false;
  bool ducked_ = false;
  bool duck_confirmed_ = false;
};
#endif
