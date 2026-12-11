import AppKit
import LorvexCore
import SwiftUI

struct WorkSessionTimelineScrubber: View {
  @Binding var start: Date
  @Binding var end: Date
  let sessions: [LorvexWorkSession]
  let timeZone: TimeZone
  @State private var origin: Date
  @State private var position = ScrollPosition(x: 0)
  @State private var offset: CGFloat = 0
  @State private var viewport: CGFloat = 0
  @State private var drag: IntervalDrag?
  private let pointsPerHour: CGFloat = 72
  private let handleWidth: CGFloat = 14
  private let space = "workScrubberViewport"

  private struct IntervalDrag {
    let edit: WorkSessionIntervalMath.Edit
    let baseline: DateInterval
    let anchorX: CGFloat
    var pointer: CGFloat
  }

  init(start: Binding<Date>, end: Binding<Date>, sessions: [LorvexWorkSession], timeZone: TimeZone) {
    _start = start
    _end = end
    self.sessions = sessions
    self.timeZone = timeZone
    _origin = State(initialValue: LorvexDateFormatters.gregorianCalendar(timeZone: timeZone)
      .startOfDay(for: start.wrappedValue))
  }

  private var calendar: Calendar { LorvexDateFormatters.gregorianCalendar(timeZone: timeZone) }
  private var trackEnd: Date { max(calendar.date(byAdding: .day, value: 2, to: origin) ?? end, end) }
  private var width: CGFloat { x(trackEnd) }
  private func x(_ date: Date) -> CGFloat { date.timeIntervalSince(origin) / 3600 * pointsPerHour }
  private func date(_ x: CGFloat) -> Date { origin.addingTimeInterval(x / pointsPerHour * 3600) }
  private var visibleSessions: [LorvexWorkSession] {
    sessions.filter { $0.start < trackEnd && ($0.end ?? Date()) > origin }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: LorvexDesign.Spacing.xs) {
      ScrollView(.horizontal) {
        ZStack(alignment: .topLeading) {
          Rectangle().fill(.quaternary.opacity(0.2))
            .contentShape(Rectangle()).gesture(gesture(.create))
          ticks
          ForEach(visibleSessions) { row in
            let left = x(max(origin, row.start))
            let right = x(min(trackEnd, row.end ?? Date()))
            Rectangle().fill(LorvexDesign.Palette.neutral.opacity(0.25))
              .frame(width: max(0, right - left), height: 20).offset(x: left, y: 46)
              .help(row.taskTitle + " · " + WorkSessionCopy.range(row, timeZone: timeZone))
              .contentShape(Rectangle()).gesture(gesture(.create))
          }
          future
          selection
        }
        .frame(width: width, height: 94)
        .padding(.horizontal, handleWidth)
      }
      .scrollPosition($position)
      .onScrollGeometryChange(for: CGSize.self) { geometry in
        CGSize(width: geometry.contentOffset.x, height: geometry.containerSize.width)
      } action: { _, value in offset = value.width; viewport = value.height }
      .coordinateSpace(name: space)
      .onAppear { center() }
      .onChange(of: start) { _, value in
        guard drag == nil else { return }
        let day = calendar.startOfDay(for: value)
        if day != origin { origin = day }
        center()
      }
      .onChange(of: end) { _, _ in if drag == nil { center() } }
      .task(id: drag != nil) {
        while let value = drag, !Task.isCancelled {
          let direction: CGFloat = value.pointer < 28 ? -1 : value.pointer > viewport - 28 ? 1 : 0
          if viewport > 56, direction != 0 {
            let next = min(max(0, width + handleWidth * 2 - viewport), max(0, offset + direction * 6))
            offset = next
            position.scrollTo(x: next)
            update(value)
          }
          try? await Task.sleep(for: .milliseconds(30))
        }
      }
      Text(WorkSessionEditorCopy.dragHint)
        .font(LorvexDesign.Typography.tertiaryText).foregroundStyle(.secondary)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("work.interval.scrubber")
  }

  private var ticks: some View {
    ForEach(0...Int(ceil(width / pointsPerHour)), id: \.self) { hour in
      let at = origin.addingTimeInterval(Double(hour) * 3600)
      VStack(alignment: .leading, spacing: LorvexDesign.Spacing.xs) {
        Text(LorvexDateFormatters.clockTime(at, timeZone: timeZone))
          .font(LorvexDesign.Typography.tertiaryText).monospacedDigit()
        Rectangle().fill(.tertiary).frame(width: 1, height: 54)
      }.offset(x: CGFloat(hour) * pointsPerHour)
        .allowsHitTesting(false)
    }
  }

  @ViewBuilder private var future: some View {
    let left = max(0, min(width, x(Date())))
    if left < width {
      WorkSessionFutureHatching().frame(width: width - left, height: 94).offset(x: left)
        .allowsHitTesting(false)
      Rectangle().fill(LorvexDesign.Palette.nowIndicator).frame(width: 1, height: 94)
        .offset(x: left).allowsHitTesting(false)
    }
  }

  private var selection: some View {
    let length = max(1, x(end) - x(start))
    let conflicts = WorkSessionIntervalMath.conflicts(
      DateInterval(start: start, end: max(start, end)), sessions: sessions, now: Date())
    let color = conflicts.isEmpty ? LorvexDesign.Palette.accent : LorvexDesign.Palette.warning
    return ZStack(alignment: .topLeading) {
      RoundedRectangle(cornerRadius: LorvexDesign.Radius.s)
        .fill(color.opacity(0.16)).overlay {
          RoundedRectangle(cornerRadius: LorvexDesign.Radius.s).strokeBorder(color, lineWidth: 1)
        }
        .contentShape(Rectangle()).gesture(gesture(.move))
      ForEach(conflicts) { row in
        Rectangle().fill(LorvexDesign.Palette.warning.opacity(0.4))
          .frame(width: max(0, x(min(end, row.end ?? Date())) - x(max(start, row.start))), height: 38)
          .offset(x: x(max(start, row.start)) - x(start)).allowsHitTesting(false)
      }
      grip(.start, label: WorkSessionCopy.start, color: color).offset(x: -handleWidth)
      grip(.end, label: WorkSessionCopy.end, color: color).offset(x: length)
    }
    .frame(width: length, height: 38).offset(x: x(start), y: 32)
    .accessibilityElement(children: .contain)
  }

  private func grip(_ edit: WorkSessionIntervalMath.Edit, label: String, color: Color) -> some View {
    RoundedRectangle(cornerRadius: LorvexDesign.Radius.s)
      .fill(color).frame(width: 6, height: 38)
      .overlay { Capsule().fill(.background).frame(width: 2, height: 18) }
      .frame(width: handleWidth, alignment: edit == .start ? .trailing : .leading)
      .contentShape(Rectangle()).gesture(gesture(edit))
      .pointerStyle(.columnResize)
      .accessibilityLabel(label).accessibilityValue(LorvexDateFormatters.clockTime(edit == .start ? start : end, timeZone: timeZone))
      .accessibilityAdjustableAction { direction in
        let baseline = DateInterval(start: start, end: max(start, end))
        apply(WorkSessionIntervalMath.adjusted(baseline, edit: edit,
          seconds: direction == .increment ? 60 : -60, origin: origin,
          bounds: origin...max(origin, min(trackEnd, Date())), step: 1, edges: [], tolerance: 0))
      }
      .accessibilityIdentifier(edit == .start ? "work.interval.startHandle" : "work.interval.endHandle")
  }

  private func gesture(_ edit: WorkSessionIntervalMath.Edit) -> some Gesture {
    DragGesture(minimumDistance: 3, coordinateSpace: .named(space))
      .onChanged { value in
        if drag == nil {
          let anchor = value.startLocation.x + offset
          let at = WorkSessionIntervalMath.snapped(date(anchor - handleWidth), origin: origin, step: snapStep, edges: snapEdges, tolerance: snapTolerance)
          drag = IntervalDrag(edit: edit,
            baseline: edit == .create ? DateInterval(start: at, duration: 0)
              : DateInterval(start: start, end: max(start, end)),
            anchorX: anchor, pointer: value.location.x)
        }
        drag?.pointer = value.location.x
        if let drag { update(drag) }
      }
      .onEnded { _ in drag = nil }
  }

  private func update(_ value: IntervalDrag) {
    apply(WorkSessionIntervalMath.adjusted(value.baseline, edit: value.edit,
      seconds: (value.pointer + offset - value.anchorX) / pointsPerHour * 3600, origin: origin,
      bounds: origin...max(origin, min(trackEnd, Date())),
      step: snapStep, edges: snapEdges, tolerance: snapTolerance))
  }

  private var snapStep: Int { NSEvent.modifierFlags.contains(.option) ? 1 : 5 }
  private var snapEdges: [Date] { visibleSessions.flatMap { [$0.start, $0.end ?? Date()] } }
  private var snapTolerance: TimeInterval { 5 / pointsPerHour * 3600 }

  private func apply(_ value: DateInterval) { start = value.start; end = value.end }
  private func center() {
    position.scrollTo(x: max(0, (x(start) + x(end)) / 2 + handleWidth - max(viewport, 440) / 2))
  }
}

struct WorkSessionFutureHatching: View {
  var body: some View {
    Canvas { context, size in
      context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(LorvexDesign.Palette.neutral.opacity(0.08)))
      var path = Path()
      for x in stride(from: -size.height, through: size.width, by: 10) {
        path.move(to: CGPoint(x: x, y: size.height))
        path.addLine(to: CGPoint(x: x + size.height, y: 0))
      }
      context.stroke(path, with: .color(LorvexDesign.Palette.neutral.opacity(0.14)), lineWidth: 1)
    }
  }
}
