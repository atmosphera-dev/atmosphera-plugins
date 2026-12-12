import QtQuick
import QtTest
import "../FileItems.js" as FileItems
import "../editor/WorkspaceState.js" as WorkspaceState

TestCase {
  name: "PlaygroundWorkspaceState"

  function test_dotPoints() {
    const points = WorkspaceState.dotPoints(87, 64, 24);
    compare(points.length, 12);
    compare(points[0], Qt.point(12, 12));
    compare(points[points.length - 1], Qt.point(84, 60));
    verify(points.every(point => point.x >= 0 && point.x < 87 && point.y >= 0 && point.y < 64));
    compare(WorkspaceState.dotPoints(36, 36, 24), [Qt.point(12, 12)]);
    compare(WorkspaceState.dotPoints(0, 72, 24), []);
    compare(WorkspaceState.dotPoints(72, 72, 0), []);
  }

  function test_seatsFollowSelectionNotDraftReadiness() {
    const first = "id:zebra";
    const second = "id:amber";
    const top = {pluginKey: first, role: "barWidget", edge: "top"};
    const bottom = {pluginKey: first, role: "barWidget", edge: "bottom"};
    const panel = {pluginKey: first, role: "panel", edge: ""};
    const desktop = {pluginKey: first, role: "desktopWidget", edge: ""};
    const other = {pluginKey: second, role: "barWidget", edge: "top"};
    const unselected = {pluginKey: "id:removed", role: "barWidget", edge: "top"};
    const parts = items => new Map(items.map(item => [item.role + ":" + item.edge, item]));
    const arrivals = new Map([[unselected.pluginKey, parts([unselected])], [second, parts([other])],
      [first, parts([desktop, bottom, panel, top])]]);
    const ordered = [top, bottom, panel, desktop, other];
    compare(WorkspaceState.seatOrder([first, second], arrivals), ordered);
    compare(WorkspaceState.seatOrder([first, second], new Map([[first, parts([top, panel, desktop, bottom])],
      [second, parts([other])]])), ordered);
    compare(WorkspaceState.seatOrder([second, first], arrivals), [other, top, bottom, panel, desktop]);
    compare(WorkspaceState.seatOrder([], arrivals), []);
    compare(Array.from(arrivals.get(first).values()), [desktop, bottom, panel, top]);
  }

  function test_positionRoundTripAndResize() {
    const id = "012345:clock/panel";
    const area = Qt.rect(0, 0, 800, 600);
    const point = Qt.point(200, 300);
    const saved = WorkspaceState.positionsToState({[id]: point}, area);
    compare(saved, {[id]: {x: 0.25, y: 0.5}});
    compare(WorkspaceState.positionFromState(saved[id], area), point);
    compare(WorkspaceState.positionFromState(saved[id], Qt.rect(0, 0, 400, 300)), Qt.point(100, 150));
    compare(WorkspaceState.positionFromState(null, area), null);
    compare(WorkspaceState.positionFromState({x: "0.25", y: 0.5}, area), null);
    compare(WorkspaceState.positionsToState({[id]: point}, Qt.rect(0, 0, 0, 0)), {});
  }

  function test_editorWidth() {
    compare(WorkspaceState.editorWidth(1440, null, 1), 615);
    compare(WorkspaceState.editorWidth(2560, undefined, 1), 820);
    compare(WorkspaceState.editorWidth(1000, 0.5, 1), 500);
    compare(WorkspaceState.editorWidth(1000, 0.1, 1), 360);
    compare(WorkspaceState.editorWidth(1000, 0.9, 1), 680);
    compare(WorkspaceState.editorWidth(600, 0.2, 1), 280);
    compare(WorkspaceState.editorWidth(300, 0.5, 1), 0);
    compare(WorkspaceState.editorWidth(1440, 0.1, 2), 720);
    compare(WorkspaceState.editorWidth(1440, 0.9, 2), 800);

    const minimumWindowWidth = 720;
    const initial = WorkspaceState.editorWidth(minimumWindowWidth, null, 1);
    compare(initial, 360);
    compare(WorkspaceState.editorWidth(minimumWindowWidth, (initial + 24) / minimumWindowWidth, 1), 384);
    compare(WorkspaceState.editorWidth(minimumWindowWidth, (initial - 24) / minimumWindowWidth, 1), 360);
  }

  function test_reconcilesEditorShare() {
    compare(WorkspaceState.reconcile({editorShare: 0.42}, []), {keys: [], positions: {}, editorShare: 0.42});
    for (const editorShare of [null, undefined, 0, 1, -0.1, 2, NaN, Infinity, "0.42"])
      compare(WorkspaceState.reconcile({editorShare}, []), {keys: [], positions: {}});
  }

  function test_prunesRemovedAndInvalidPlacements() {
    const clock = "012345:clock";
    const weather = "012345:weather";
    const point = {x: 0.25, y: 0.5};
    const positions = {[clock + "/panel"]: point, [weather + "/desktopWidget"]: point,
      [clock + "/barWidget/top"]: point, [clock + "/desktopWidget"]: {x: -0.1, y: 0.5}};
    compare(WorkspaceState.prunePositions(positions, [clock]), {[clock + "/panel"]: point});
    compare(WorkspaceState.prunePositions(positions, []), {});
    compare(WorkspaceState.reconcile({keys: [weather, clock, weather, "missing"], positions}, [clock, weather]),
      {keys: [weather, clock], positions: {[clock + "/panel"]: point, [weather + "/desktopWidget"]: point}});
    compare(WorkspaceState.reconcile(null, [clock]), {keys: [], positions: {}});
  }

  function test_knownFilePlacementsSurviveRemoval() {
    const path = "/home/tester/desk/Gauge.qml";
    const gauge = FileItems.fileKey(path);
    const unknown = FileItems.fileKey("/home/tester/desk/Notes.qml");
    const id = gauge + "/desktopWidget";
    const clock = "012345:clock";
    const point = {x: 0.25, y: 0.5};
    const positions = {[id]: point, [unknown + "/desktopWidget"]: point, [gauge + "/panel"]: point,
      [gauge + "/desktopWidget/bottom"]: point, [clock + "/panel"]: point};
    compare(Array.from(WorkspaceState.knownFileKeys([path, path, null, "relative.qml"])), [gauge]);
    compare(WorkspaceState.prunePositions(positions, [clock, unknown], [path]),
      {[id]: point, [clock + "/panel"]: point});
    compare(WorkspaceState.reconcile({keys: [unknown, gauge, clock, gauge], positions}, [clock, unknown], [path]),
      {keys: [gauge, clock], positions: {[id]: point, [clock + "/panel"]: point}});
    compare(WorkspaceState.reconcile({keys: [], positions}, [clock], [path]), {keys: [], positions: {[id]: point}});
    compare(WorkspaceState.reconcile({keys: [], positions}, [clock], []), {keys: [], positions: {}});
  }
}
