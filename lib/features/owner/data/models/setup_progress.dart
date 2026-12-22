/// A step of the guided facility set-up, in the order the owner meets them.
enum SetupStep {
  details('details'),
  location('location'),
  photos('photos'),
  amenities('amenities'),
  gates('gates'),
  rates('rates'),
  hours('hours');

  const SetupStep(this.wire);

  /// The key the API uses in `setup_progress`.
  final String wire;

  static SetupStep? fromWire(Object? wire) =>
      values.where((step) => step.wire == wire).firstOrNull;
}

/// Where a facility's set-up stands, as the API decides it: each step done
/// or not, which steps are required, and whether it can be submitted. The
/// app never works this out itself.
class SetupProgress {
  const SetupProgress({
    this.done = const {},
    this.required = const [],
    this.canSubmit = false,
  });

  /// Nothing known: every step not done, nothing to submit.
  static const SetupProgress empty = SetupProgress();

  /// The steps the API says are done.
  final Set<SetupStep> done;

  /// The steps the API needs before the facility can be submitted.
  final List<SetupStep> required;

  final bool canSubmit;

  bool isDone(SetupStep step) => done.contains(step);

  bool isRequired(SetupStep step) => required.contains(step);

  /// The required steps still to do, in step order.
  List<SetupStep> get missing => [
    for (final step in SetupStep.values)
      if (isRequired(step) && !isDone(step)) step,
  ];

  /// The first step not done, required ones first; null when all are done.
  SetupStep? get next =>
      missing.firstOrNull ??
      SetupStep.values.where((step) => !isDone(step)).firstOrNull;

  static SetupProgress fromJson(Object? json) {
    if (json is! Map) return empty;
    final steps = json['steps'];
    final required = json['required'];
    return SetupProgress(
      done: {
        if (steps is Map)
          for (final entry in steps.entries)
            if (entry.value == true)
              if (SetupStep.fromWire(entry.key) case final step?) step,
      },
      required: [
        if (required is List)
          for (final wire in required)
            if (SetupStep.fromWire(wire) case final step?) step,
      ],
      canSubmit: json['can_submit'] == true,
    );
  }

  static Map<String, dynamic> toJsonOf(SetupProgress progress) => {
    'steps': {
      for (final step in SetupStep.values) step.wire: progress.isDone(step),
    },
    'required': [for (final step in progress.required) step.wire],
    'can_submit': progress.canSubmit,
  };

  @override
  bool operator ==(Object other) =>
      other is SetupProgress &&
      other.canSubmit == canSubmit &&
      other.done.length == done.length &&
      other.done.containsAll(done) &&
      other.required.length == required.length &&
      other.required.every(required.contains);

  @override
  int get hashCode => Object.hash(
    canSubmit,
    Object.hashAllUnordered(done),
    Object.hashAll(required),
  );
}
