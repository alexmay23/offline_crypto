abstract class Prefetch {
  Future<void> prefetch();
}

class LambdaPrefetch implements Prefetch {
  final Future<void> Function() lambda;

  LambdaPrefetch(this.lambda);

  @override
  Future<void> prefetch() => lambda();
}

class PrefetchManager implements Prefetch {
  final List<Prefetch> _children = [];

  void register(Prefetch prefetch) {
    _children.add(prefetch);
  }

  @override
  Future<void> prefetch() async {
    await Future.wait(_children.map((e) => e.prefetch()));
  }
}
