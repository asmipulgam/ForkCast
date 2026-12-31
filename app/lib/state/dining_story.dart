import '../core/time.dart';
import '../data/models.dart';

/// Tine's line about the student's usual hall, in three parts so the middle
/// can be bold.
typedef DiningStory = ({String before, String strong, String after, bool sad});

/// True when the usual hall needs a heads-up today: closed, late or early.
/// Stale data never triggers one.
bool usualHasNews(DiningHall? h) =>
    h != null && !h.isStale && (h.isClosed || h.closesEarly || h.opensLate);

DiningStory diningStory(DiningInfo info, DateTime now) {
  final usual = info.usual;
  final alt = nearestOpen(info.halls, now, except: usual?.id);
  if (info.halls.every((h) => h.isStale || h.stateAt(now) == HallState.unconfirmed)) {
    return (before: "I couldn't confirm today's hours, so ", strong: 'check before you go', after: '.', sad: true);
  }
  if (info.halls.every((h) => h.stateAt(now) == HallState.closed)) {
    return (before: '', strong: 'Every hall is closed', after: ' right now. Time for a snack stash.', sad: true);
  }
  if (usual == null) {
    return alt == null
        ? (before: 'Nothing is open just yet. Check the times below.', strong: '', after: '', sad: false)
        : (before: '', strong: alt.name, after: ' is your closest open spot right now.', sad: false);
  }
  final problem = switch (usual) {
    _ when usual.isStale => "I couldn't confirm your usual spot's hours. ",
    _ when usual.isClosed => 'Your usual spot is closed today. ',
    _ when usual.stateAt(now) == HallState.closed => 'Your usual spot is done for today. ',
    _ when usual.closesEarly => 'Your usual spot closes early today. ',
    _ when usual.opensLate && usual.stateAt(now) == HallState.opensLater =>
      'Your usual spot opens late today. ',
    _ => null,
  };
  if (problem == null) {
    return usual.isOpenAt(now)
        ? (before: 'Good news: ', strong: usual.name, after: ' is open like usual.', sad: false)
        : (before: '', strong: usual.name, after: ' opens at ${shortHour(usual.opensAt!)}.', sad: false);
  }
  return alt == null
      ? (before: '${problem}Nothing else is open right now.', strong: '', after: '', sad: true)
      : (before: "${problem}Don't worry, ", strong: alt.name, after: ' has you covered.', sad: true);
}

/// The Today card: a bold headline and the nearest alternative.
({String headline, String rest}) lunchHeadsUp(DiningInfo info, DateTime now) {
  final h = info.usual!;
  final headline = h.isClosed
      ? '${h.name} is closed today.'
      : h.closesEarly
          ? '${h.name} closes at ${bareHour(h.closesAt!)} today.'
          : '${h.name} opens at ${bareHour(h.opensAt!)} today.';
  final alt = nearestOpen(info.halls, now, except: h.id);
  if (alt == null) return (headline: headline, rest: 'Nothing else is open right now.');
  final walk = alt.walkMinutes == null ? '' : ', just ${alt.walkMinutes} min away';
  return (headline: headline, rest: "${alt.name}'s open till ${bareHour(alt.closesAt!)}$walk.");
}
