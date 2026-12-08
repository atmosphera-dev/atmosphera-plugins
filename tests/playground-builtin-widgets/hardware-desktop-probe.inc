      IpcHandler {
        target: "builtinHardwareDesktop"

        function placements(): string {
          const rows = [];
          for (let i = 0; i < widgetRepeater.count; ++i) {
            const loader = widgetRepeater.itemAt(i);
            const item = loader?.item;
            if (!item?.visible || !item.statType) continue;
            const rect = item.mapToItem(null, 0, 0, item.width, item.height);
            rows.push({id: loader.modelData.id, stat: item.statType, x: rect.x, y: rect.y,
                       width: rect.width, height: rect.height, samplingId: item.samplingId});
          }
          return JSON.stringify(rows);
        }
      }
