  QtObject {
    id: motionProbe
    property int nextReceiver: 0
    property var watcher: null
    property var calibrator: null
    property Component observer: Component {
      HoverHandler {
        id: watcher
        blocking: false
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        required property Item receiver
        property int receiverId: 0
        property var motion: null

        function record() {
          if (!receiver || !parent || !motionProbe.contains(parent, parent.mapToGlobal(point.position))) return;
          const globalPoint = parent.mapToGlobal(point.position);
          // The relays map 0..extent-1 onto the whole output, not its pixel centres.
          const output = Quickshell.screens[0];
          const received = [Math.round(globalPoint.x * (output.width - 1) / output.width),
                            Math.round(globalPoint.y * (output.height - 1) / output.height)];
          const local = parent.mapToItem(null, point.position);
          if (motion?.local[0] === local.x && motion?.local[1] === local.y) return;
          motion = {sequence: (motion?.sequence ?? 0) + 1, point: received,
                    local: [local.x, local.y],
                    receiverGeometry: motionProbe.geometry(receiver)};
        }

        onPointChanged: record()
      }
    }

    function geometry(item) {
      const from = item.mapToGlobal(0, 0);
      const to = item.mapToGlobal(item.width, item.height);
      return [from.x, from.y, to.x, to.y];
    }

    function contains(item, globalPoint) {
      if (!item?.visible || item.width <= 0 || item.height <= 0 || !item.contains(item.mapFromGlobal(globalPoint))) return false;
      for (let ancestor = item.parent; ancestor; ancestor = ancestor.parent) {
        if (ancestor.clip && !ancestor.contains(ancestor.mapFromGlobal(globalPoint))) return false;
      }
      return true;
    }

    function hit(items, point) {
      return items.filter(([, item]) => contains(item, point)).map(([name]) => name).join(", ") || "<no control>";
    }

    function receipt(handler, shape) {
      const motion = handler?.motion;
      return motion && String(motion.receiverGeometry) === String(shape) ? motion : null;
    }

    function surfaceState(item, surface, alternate) {
      const local = item.mapToItem(null, item.width / 2, item.height / 2);
      const seed = item.mapToGlobal(item.width / 2, item.height / 2);
      const origin = surface.mapToGlobal(0, 0);
      const output = Quickshell.screens[0];
      return {center: [local.x, local.y], seed: [Math.round(seed.x), Math.round(seed.y)],
        otherSeed: [Math.round(seed.x), Math.round(seed.y + (local.y + 3 < surface.height ? 3 : -3))],
        alternate: alternate && [alternate[0] - origin.x, alternate[1] - origin.y],
        extent: [output.width, output.height], calibration: receipt(calibrator, geometry(surface))};
    }

    function barState(address, widgetId) {
      const rows = examplesFixture.liveBarRows();
      const intended = examplesFixture.liveBarRow(address, rows);
      if (intended?.widgetId !== widgetId) return "null";
      const items = rows.filter(row => row.screen === intended.screen)
        .map(row => [row.address, row.instance]);
      return state(items, address, null, true);
    }

    function state(items, name, receiver, layerShell = false) {
      const item = items.find(([id]) => id === name)?.[1];
      if (!item?.visible || item.width <= 0 || item.height <= 0) return "null";
      receiver = receiver ?? item;
      if (!receiver.enabled) return "null";
      const surface = receiver.Window.window?.contentItem;
      if (!surface) return "null";
      // Qt puts a Flickable's pointer handler on its scrolling content item.
      // The parent maps delivered coordinates; the verified receiver owns the receipt.
      if (watcher?.receiver !== receiver) {
        watcher?.destroy();
        watcher = observer.createObject(receiver, {receiver, receiverId: ++nextReceiver});
      }
      if (layerShell && calibrator?.receiver !== surface) {
        calibrator?.destroy();
        calibrator = observer.createObject(surface, {receiver: surface, receiverId: ++nextReceiver});
      }

      const middle = item.mapToGlobal(item.width / 2, item.height / 2);
      const center = [Math.round(middle.x), Math.round(middle.y)];
      const here = hit(items, Qt.point(...center));
      const alternate = [[3, 0], [-3, 0], [0, 3], [0, -3]].map(([dx, dy]) => [center[0] + dx, center[1] + dy])
        .find(point => hit(items, Qt.point(...point)) === name && contains(receiver, Qt.point(...point))) ?? null;
      const receiverGeometry = geometry(receiver);
      const output = Quickshell.screens[0];
      return JSON.stringify({point: center, alternate, hit: here,
        geometry: [watcher.receiverId, layerShell ? calibrator.receiverId : 0, geometry(surface),
                   geometry(item), receiverGeometry, output.name, output.x, output.y, output.width, output.height],
        layer: layerShell ? surfaceState(item, surface, alternate) : null,
        motion: receipt(watcher, receiverGeometry)});
    }
  }

  IpcHandler {
    target: "cohortEditor"

    function sourceTabFocus(): string {
      const win = editorFixture.window();
      const window = win?.contentItem.Window.window;
      if (!window?.active) return "null";
      const source = editorFixture.find(win.contentItem, "playgroundCodeText");
      return JSON.stringify({item: String(window.activeFocusItem), sourceFocused: !!source?.activeFocus});
    }

    function clickState(role: string, name: string, detail: string): string {
      const win = editorFixture.window();
      if (role === "editor")
        return motionProbe.state([[name, editorFixture.find(win?.contentItem, name)]], name);
      const frames = win?.previewOwner.frames.get(detail);
      const items = Array.from(frames?.values() ?? []).filter(item => item.role === role);
      return motionProbe.state(items.map(item => [item.role, item]), name);
    }
  }
