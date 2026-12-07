      IpcHandler {
        target: "builtinDesktop"

        function desktopBoxes(): string {
          const boxes = [];
          for (let i = 0; i < widgetRepeater.count; ++i) {
            const item = widgetRepeater.itemAt(i)?.item;
            if (item?.visible && item.clockStyle) {
              const rect = item.mapToItem(null, 0, 0, item.width, item.height);
              boxes.push([rect.x, rect.y, rect.width, rect.height]);
            }
          }
          return JSON.stringify(boxes);
        }

        function desktopClocks(): string {
          const rows = [];
          function texts(item) {
            if (!item?.visible) return [];
            const labels = typeof item.text === "string" && item.text !== "" ? [item.text] : [];
            return labels.concat(...(item.children ?? []).map(texts));
          }
          for (let i = 0; i < widgetRepeater.count; ++i) {
            const loader = widgetRepeater.itemAt(i);
            const item = loader?.item;
            if (item?.visible && item.clockStyle && item.width > 0 && item.height > 0)
              rows.push({id: loader.modelData.id, style: item.clockStyle, width: item.width,
                height: item.height, texts: texts(item)});
          }
          return JSON.stringify(rows);
        }
      }
