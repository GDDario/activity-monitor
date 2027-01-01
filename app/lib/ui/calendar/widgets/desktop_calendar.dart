import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/task.dart';
import 'package:app/ui/calendar/view_models/calendar_view_model.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/core/widgets/split_view.dart';
import 'package:app/ui/tasks/view_models/task_actions_view_model.dart';
import 'package:app/ui/tasks/widgets/undo_bar.dart';

import 'calendar_date_grid.dart';
import 'calendar_filters.dart';
import 'calendar_legend.dart';
import 'calendar_text.dart';
import 'desktop_calendar_day.dart';
import 'desktop_calendar_grid.dart';

/// The calendar on wide windows: the grid with the selected day beside it, or
/// under it where both do not fit (REQ-DSK-008, 012).
class DesktopCalendar extends StatelessWidget {
  const DesktopCalendar({
    super.key,
    required this.model,
    required this.actions,
    required this.today,
    required this.onCreate,
    required this.onFocus,
    required this.onEdit,
    required this.onOpen,
  });
  final CalendarViewModel model;
  final TaskActionsViewModel actions;
  final DateTime today;
  final VoidCallback? onCreate;
  final ValueChanged<TaskAggregate> onFocus, onEdit, onOpen;

  /// The narrowest grid, at normal text size, whose cells can name tasks.
  static const _titlesWidth = 700.0;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: actions,
    builder: (context, _) {
      final day = DesktopCalendarDay(
        model: model,
        actions: actions,
        onCreate: onCreate,
        onFocus: onFocus,
        onEdit: onEdit,
        onOpen: onOpen,
      );
      return SplitView(
        widths: SplitWidths.calendar,
        details: day,
        list: (context, hasRoom) => UndoBarOverlay(
          actions: actions,
          child: _page(context, below: hasRoom ? null : day),
        ),
      );
    },
  );

  Widget _page(BuildContext context, {Widget? below}) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = max(1.0, MediaQuery.textScalerOf(context).scale(14) / 14);
      final titles = constraints.maxWidth - 48 >= _titlesWidth * scale;
      const sides = EdgeInsets.symmetric(horizontal: 24);
      final feedback = actions.messageKey != null || actions.failure != null;
      return CustomScrollView(
        primary: false,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
            sliver: SliverToBoxAdapter(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 20,
                runSpacing: 4,
                children: [
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: calendarFilterChips(context, model, quiet: true),
                  ),
                  CalendarLegend(titles: titles),
                ],
              ),
            ),
          ),
          if (model.calendar.data != null &&
              model.calendar.selectedEntries.isNotEmpty)
            SliverPadding(
              padding: sides,
              sliver: SliverToBoxAdapter(
                child: LoadingRegion(
                  loading: model.isLoading,
                  label: calendarText(
                    context,
                    'Loading calendar…',
                    'Carregando calendário…',
                  ),
                  placeholder: const QuietThread(),
                  child: const SizedBox.shrink(),
                ),
              ),
            ),
          if (titles)
            // Cells share what is left of the window under the filters.
            SliverLayoutBuilder(
              builder: (context, sliver) => SliverPadding(
                padding: sides,
                sliver: SliverToBoxAdapter(
                  child: DesktopCalendarGrid(
                    model: model,
                    today: today,
                    height:
                        sliver.viewportMainAxisExtent -
                        sliver.precedingScrollExtent -
                        16,
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: sides,
              sliver: SliverToBoxAdapter(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: CalendarDateGrid(model: model),
                  ),
                ),
              ),
            ),
          if (below != null) SliverToBoxAdapter(child: below),
          SliverToBoxAdapter(
            child: SizedBox(
              height: feedback ? UndoBarOverlay.inset(context) : 16,
            ),
          ),
        ],
      );
    },
  );
}
