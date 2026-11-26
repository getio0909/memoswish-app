#include "../../windows/runner/audio_interruption_state.h"
#include <cassert>
#include <initializer_list>

int main() {
  using State = AudioInterruptionState;
  State volume;
  assert(!volume.interrupted());
  assert(volume.Apply(State::kUnmute) == State::kNone);
  assert(volume.Apply(State::kDuck) == State::kDuck);
  assert(volume.duck_confirmed());
  // 激活快照只读聚合状态，不消耗它，也不依赖重复回调。
  for (int activation = 0; activation < 3; ++activation) {
    assert(volume.interrupted());
    assert(volume.Apply(State::kDuck) == State::kNone);
    assert(volume.interrupted());
  }
  assert(volume.Apply(State::kUnmute) == State::kNone);
  assert(volume.Apply(State::kUnmute) == State::kNone);
  assert(volume.Apply(State::kUnduck) == State::kUnduck);
  assert(!volume.interrupted());
  assert(volume.Apply(State::kUnduck) == State::kNone);

  // 新 endpoint 重新读取 mute，通信原因跨注册保留但不再确认。
  State endpoint_a;
  endpoint_a.Apply(State::kMute);
  endpoint_a.Apply(State::kDuck);
  State& endpoint_b = endpoint_a;
  endpoint_b.RegistrationEnded();
  endpoint_b.Apply(State::kUnmute);
  assert(!endpoint_b.muted());
  assert(endpoint_b.ducked());
  assert(!endpoint_b.duck_confirmed());
  assert(endpoint_b.interrupted());
  // 重试及重复注销不等于通信结束，只有 unduck 能清除记忆。
  endpoint_b.RegistrationEnded();
  assert(endpoint_b.ducked() && !endpoint_b.duck_confirmed());
  endpoint_b.Apply(State::kMute);
  endpoint_b.Apply(State::kDuck);
  assert(endpoint_b.duck_confirmed());
  endpoint_b.Apply(State::kUnmute);
  assert(endpoint_b.ducked() && endpoint_b.duck_confirmed());
  endpoint_b.RegistrationEnded();
  endpoint_b.Apply(State::kUnduck);
  assert(!endpoint_b.ducked() && !endpoint_b.duck_confirmed());
  assert(!endpoint_b.interrupted());

  // 覆盖两种开始顺序与两种恢复顺序，最后一个原因结束才允许恢复。
  for (bool mute_first : {true, false}) {
    for (bool unmute_first : {true, false}) {
      State overlap;
      assert(overlap.Apply(mute_first ? State::kMute : State::kDuck) == State::kDuck);
      assert(overlap.interrupted());
      assert(overlap.Apply(mute_first ? State::kDuck : State::kMute) == State::kNone);
      assert(overlap.interrupted());
      assert(overlap.muted());
      assert(overlap.ducked());
      assert(overlap.Apply(unmute_first ? State::kUnmute : State::kUnduck) == State::kNone);
      assert(overlap.interrupted());
      assert(overlap.Apply(unmute_first ? State::kUnduck : State::kUnmute) == State::kUnduck);
      assert(!overlap.interrupted());
      assert(!overlap.muted());
      assert(!overlap.ducked());
    }
  }
}
