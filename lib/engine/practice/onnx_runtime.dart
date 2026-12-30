/// ONNX Runtime 的最小绑定：只用到加载模型、送入张量和取回结果。
///
/// Android 随 App 打包 64 位 ARM 的 `libonnxruntime.so`；其他平台没有，由调用方退回到自己对照。
library;

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

typedef _Status = Pointer<Void>;
typedef _Handle = Pointer<Void>;
typedef _Out = Pointer<Pointer<Void>>;

/// 函数表按 `onnxruntime_c_api.h` 的声明顺序排列，只在末尾追加，序号不会变。
abstract final class _Slot {
  static const getErrorMessage = 2;
  static const createEnv = 3;
  static const createSessionFromArray = 8;
  static const run = 9;
  static const createSessionOptions = 10;
  static const setIntraOpNumThreads = 24;
  static const createTensorWithDataAsOrtValue = 49;
  static const getTensorMutableData = 51;
  static const getDimensionsCount = 61;
  static const getDimensions = 62;
  static const getTensorTypeAndShape = 65;
  static const createCpuMemoryInfo = 69;
  static const releaseStatus = 93;
  static const releaseSession = 95;
  static const releaseValue = 96;
  static const releaseTensorTypeAndShapeInfo = 99;
  static const releaseSessionOptions = 100;
}

const _apiVersion = 22;
const _float = 1;
const _int64 = 7;

class OnnxException implements Exception {
  const OnnxException(this.message);
  final String message;
  @override
  String toString() => 'OnnxException: $message';
}

final class OnnxRuntime {
  OnnxRuntime._(this._table) {
    _check(
      _fn<NativeFunction<_Status Function(Int32, Pointer<Utf8>, _Out)>>(_Slot.createEnv)
          .asFunction<_Status Function(int, Pointer<Utf8>, _Out)>()(_quiet, _name, _slot),
    );
    _env = _slot.value;
    _check(
      _fn<NativeFunction<_Status Function(Int32, Int32, _Out)>>(_Slot.createCpuMemoryInfo)
          .asFunction<_Status Function(int, int, _Out)>()(0, 0, _slot),
    );
    _memory = _slot.value;
  }

  /// 打不开时返回 null，例如 32 位手机没有这个库。
  static OnnxRuntime? open([String? path]) {
    final DynamicLibrary library;
    try {
      library = DynamicLibrary.open(path ?? (Platform.isWindows ? 'onnxruntime.dll' : 'libonnxruntime.so'));
    } on ArgumentError {
      return null;
    }
    final base = library
        .lookupFunction<
          Pointer<Pointer<NativeFunction<Pointer<Pointer<Void>> Function(Uint32)>>> Function(),
          Pointer<Pointer<NativeFunction<Pointer<Pointer<Void>> Function(Uint32)>>> Function()
        >('OrtGetApiBase')();
    final table = base.value.asFunction<Pointer<Pointer<Void>> Function(int)>()(_apiVersion);
    return table == nullptr ? null : OnnxRuntime._(table);
  }

  /// 只记录错误。
  static const _quiet = 3;

  final Pointer<Pointer<Void>> _table;
  final _slot = calloc<Pointer<Void>>();
  final _name = 'memoswish'.toNativeUtf8();
  late final _Handle _env;
  late final _Handle _memory;
  final _sessions = <_Handle>[];

  Pointer<T> _fn<T extends NativeType>(int slot) => (_table + slot).value.cast();

  late final _release = {
    for (final slot in const [
      _Slot.releaseStatus,
      _Slot.releaseSession,
      _Slot.releaseValue,
      _Slot.releaseTensorTypeAndShapeInfo,
      _Slot.releaseSessionOptions,
    ])
      slot: _fn<NativeFunction<Void Function(_Handle)>>(slot).asFunction<void Function(_Handle)>(),
  };
  late final _message = _fn<NativeFunction<Pointer<Utf8> Function(_Status)>>(_Slot.getErrorMessage)
      .asFunction<Pointer<Utf8> Function(_Status)>();
  late final _createTensor =
      _fn<NativeFunction<_Status Function(_Handle, Pointer<Void>, Size, Pointer<Int64>, Size, Int32, _Out)>>(
        _Slot.createTensorWithDataAsOrtValue,
      ).asFunction<_Status Function(_Handle, Pointer<Void>, int, Pointer<Int64>, int, int, _Out)>();
  late final _data = _fn<NativeFunction<_Status Function(_Handle, _Out)>>(_Slot.getTensorMutableData)
      .asFunction<_Status Function(_Handle, _Out)>();
  late final _shape = _fn<NativeFunction<_Status Function(_Handle, _Out)>>(_Slot.getTensorTypeAndShape)
      .asFunction<_Status Function(_Handle, _Out)>();
  late final _rank = _fn<NativeFunction<_Status Function(_Handle, Pointer<Size>)>>(_Slot.getDimensionsCount)
      .asFunction<_Status Function(_Handle, Pointer<Size>)>();
  late final _dimensions = _fn<NativeFunction<_Status Function(_Handle, Pointer<Int64>, Size)>>(_Slot.getDimensions)
      .asFunction<_Status Function(_Handle, Pointer<Int64>, int)>();
  late final _run =
      _fn<
            NativeFunction<
              _Status Function(_Handle, _Handle, Pointer<Pointer<Utf8>>, _Out, Size, Pointer<Pointer<Utf8>>, Size, _Out)
            >
          >(_Slot.run)
          .asFunction<
            _Status Function(_Handle, _Handle, Pointer<Pointer<Utf8>>, _Out, int, Pointer<Pointer<Utf8>>, int, _Out)
          >();

  void _check(_Status status) {
    if (status == nullptr) return;
    final message = _message(status).toDartString();
    _release[_Slot.releaseStatus]!(status);
    throw OnnxException(message);
  }

  /// 加载一个模型；[inputs] 和 [outputs] 固定下来，之后按次序传值。
  OnnxModel load(Uint8List model, {required List<String> inputs, required List<String> outputs, int threads = 1}) {
    final options = calloc<Pointer<Void>>();
    final bytes = calloc<Uint8>(model.length);
    try {
      _check(
        _fn<NativeFunction<_Status Function(_Out)>>(_Slot.createSessionOptions)
            .asFunction<_Status Function(_Out)>()(options),
      );
      _check(
        _fn<NativeFunction<_Status Function(_Handle, Int32)>>(_Slot.setIntraOpNumThreads)
            .asFunction<_Status Function(_Handle, int)>()(options.value, threads),
      );
      bytes.asTypedList(model.length).setAll(0, model);
      _check(
        _fn<NativeFunction<_Status Function(_Handle, Pointer<Void>, Size, _Handle, _Out)>>(_Slot.createSessionFromArray)
            .asFunction<_Status Function(_Handle, Pointer<Void>, int, _Handle, _Out)>()(
          _env,
          bytes.cast(),
          model.length,
          options.value,
          _slot,
        ),
      );
      _sessions.add(_slot.value);
      return OnnxModel._(this, _slot.value, inputs, outputs);
    } finally {
      if (options.value != nullptr) _release[_Slot.releaseSessionOptions]!(options.value);
      calloc
        ..free(options)
        ..free(bytes);
    }
  }

  /// 释放加载过的模型，之后不能再用。
  void close() {
    _sessions
      ..forEach(_release[_Slot.releaseSession]!)
      ..clear();
  }

  OnnxValue floats(Float32List values, List<int> shape) {
    final memory = calloc<Float>(values.length);
    memory.asTypedList(values.length).setAll(0, values);
    return _tensor(memory.cast(), values.length * 4, shape, _float);
  }

  OnnxValue integers(List<int> values, List<int> shape) {
    final memory = calloc<Int64>(values.length);
    memory.asTypedList(values.length).setAll(0, values);
    return _tensor(memory.cast(), values.length * 8, shape, _int64);
  }

  OnnxValue _tensor(Pointer<Void> memory, int bytes, List<int> shape, int type) {
    final dimensions = calloc<Int64>(shape.length);
    dimensions.asTypedList(shape.length).setAll(0, shape);
    try {
      _check(_createTensor(_memory, memory, bytes, dimensions, shape.length, type, _slot));
      return OnnxValue._(this, _slot.value, memory);
    } catch (_) {
      calloc.free(memory);
      rethrow;
    } finally {
      calloc.free(dimensions);
    }
  }
}

/// 一个张量；自己分配的内存随它一起释放。
final class OnnxValue {
  OnnxValue._(this._runtime, this._handle, [this._memory]);

  final OnnxRuntime _runtime;
  final _Handle _handle;
  final Pointer<Void>? _memory;

  /// 复制出浮点内容和形状。
  ({Float32List values, List<int> shape}) read() {
    final runtime = _runtime;
    runtime._check(runtime._shape(_handle, runtime._slot));
    final info = runtime._slot.value;
    final count = calloc<Size>();
    try {
      runtime._check(runtime._rank(info, count));
      final dimensions = calloc<Int64>(count.value);
      try {
        runtime._check(runtime._dimensions(info, dimensions, count.value));
        final shape = List<int>.of(dimensions.asTypedList(count.value));
        runtime._check(runtime._data(_handle, runtime._slot));
        final length = shape.fold(1, (a, b) => a * b);
        return (values: Float32List.fromList(runtime._slot.value.cast<Float>().asTypedList(length)), shape: shape);
      } finally {
        calloc.free(dimensions);
      }
    } finally {
      calloc.free(count);
      runtime._release[_Slot.releaseTensorTypeAndShapeInfo]!(info);
    }
  }

  void free() {
    _runtime._release[_Slot.releaseValue]!(_handle);
    if (_memory case final memory?) calloc.free(memory);
  }
}

final class OnnxModel {
  OnnxModel._(this._runtime, this._session, this._inputs, this._outputs)
    : _inputNames = _names(_inputs),
      _outputNames = _names(_outputs);

  final OnnxRuntime _runtime;
  final _Handle _session;
  final List<String> _inputs;
  final List<String> _outputs;
  final Pointer<Pointer<Utf8>> _inputNames;
  final Pointer<Pointer<Utf8>> _outputNames;

  static Pointer<Pointer<Utf8>> _names(List<String> names) {
    final list = calloc<Pointer<Utf8>>(names.length);
    for (final (index, name) in names.indexed) {
      list[index] = name.toNativeUtf8();
    }
    return list;
  }

  /// 结果由调用方释放。
  List<OnnxValue> run(List<OnnxValue> inputs) {
    assert(inputs.length == _inputs.length);
    final given = calloc<Pointer<Void>>(inputs.length);
    final made = calloc<Pointer<Void>>(_outputs.length);
    try {
      for (final (index, value) in inputs.indexed) {
        given[index] = value._handle;
      }
      _runtime._check(
        _runtime._run(_session, nullptr, _inputNames, given, inputs.length, _outputNames, _outputs.length, made),
      );
      return [for (var i = 0; i < _outputs.length; i++) OnnxValue._(_runtime, made[i])];
    } finally {
      calloc
        ..free(given)
        ..free(made);
    }
  }

  void close() {
    _runtime._release[_Slot.releaseSession]!(_session);
    for (final (names, count) in [(_inputNames, _inputs.length), (_outputNames, _outputs.length)]) {
      for (var i = 0; i < count; i++) {
        calloc.free(names[i]);
      }
      calloc.free(names);
    }
  }
}
