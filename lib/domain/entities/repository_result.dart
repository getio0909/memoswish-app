/// 仓储结果携带来源、归属和采集时间，失败保留原异常与调用栈。
library;

import 'account_scope.dart';

sealed class RepositoryResult<T> {
  const RepositoryResult();

  /// 命令式调用方显式解包，错误沿用原始调用栈。
  T requireValue() => switch (this) {
    RepositoryData<T>(:final value) => value,
    Failed<T>(:final error, :final stackTrace) => Error.throwWithStackTrace(error, stackTrace),
  };
}

sealed class RepositoryData<T> extends RepositoryResult<T> {
  const RepositoryData(this.value, {required this.scope, required this.acquiredAt});
  final T value;
  final AccountScope scope;
  final DateTime acquiredAt;
}

final class Live<T> extends RepositoryData<T> {
  const Live(super.value, {required super.scope, required super.acquiredAt, this.persistenceFailure});

  /// 快照写入失败不改变已成功取得的数据来源。
  final Failed<void>? persistenceFailure;
}

final class Cached<T> extends RepositoryData<T> {
  const Cached(super.value, {required super.scope, required super.acquiredAt, required this.cause});
  final Failed<T> cause;
}

final class Demo<T> extends RepositoryData<T> {
  const Demo(super.value, {required super.acquiredAt}) : super(scope: const AccountScope.demo());
}

final class Failed<T> extends RepositoryResult<T> {
  const Failed(this.error, this.stackTrace);
  final Object error;
  final StackTrace stackTrace;
}
