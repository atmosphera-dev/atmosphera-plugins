      IpcHandler {
        target: "builtinHardwareDesktop"

        function visibleLabels(item) {
          if (!item.visible) return [];
          const labels = item.width > 0 && item.height > 0 && typeof item.text === "string" ? [item.text] : [];
          for (const child of item.children) labels.push(...visibleLabels(child));
          return labels;
        }

        function placements(): string {
          const rows = [];
          for (let i = 0; i < widgetRepeater.count; ++i) {
            const loader = widgetRepeater.itemAt(i);
            const item = loader?.item;
            if (!item?.visible || !item.statType) continue;
            const rect = item.mapToItem(null, 0, 0, item.width, item.height);
            rows.push({id: loader.modelData.id, stat: item.statType, x: rect.x, y: rect.y,
                       width: rect.width, height: rect.height, samplingId: item.samplingId,
                       labels: visibleLabels(item), historySamples: item.history?.length ?? 0});
          }
          return JSON.stringify(rows);
        }
      }
