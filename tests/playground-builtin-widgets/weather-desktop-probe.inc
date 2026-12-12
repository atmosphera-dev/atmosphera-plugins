      IpcHandler {
        target: "cohortWeatherDesktop"

        function weatherWidgets(): string {
          function texts(item) {
            if (!item?.visible) return [];
            const row = typeof item.text === "string" && item.text !== "" ? [item.text] : [];
            return row.concat(...(item.children ?? []).map(texts));
          }
          const result = [];
          for (let i = 0; i < widgetRepeater.count; ++i) {
            const loader = widgetRepeater.itemAt(i);
            const item = loader?.item;
            if (!item?.visible || !item.weatherReady) continue;
            const box = item.mapToItem(null, 0, 0, item.width, item.height);
            result.push({id: loader.modelData.id, texts: texts(item),
              box: [box.x, box.y, box.width, box.height],
              placement: item.pluginApi?.placement ?? null,
              background: item.widgetData?.showBackground ?? true,
              rounded: item.widgetData?.roundedCorners ?? true});
          }
          return JSON.stringify(result);
        }

        function openSettings(id: string): bool {
          for (let i = 0; i < widgetRepeater.count; ++i) {
            const loader = widgetRepeater.itemAt(i);
            if (loader?.modelData.id === id && loader.item?.visible) {
              loader.item.openWidgetSettings();
              return true;
            }
          }
          return false;
        }
      }
