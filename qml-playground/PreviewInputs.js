.pragma library

const barSections = ["left", "center", "right"];

function previewPlacement(surfaces, outputName) {
  let first = null;
  let preferred = null;
  for (const row of surfaces ?? []) {
    if (row.hostKind !== "bar" || row.entryPoint !== "barWidget" || row.status !== "instantiated")
      continue;
    first = first ?? row;
    const p = row.placement;
    if (!outputName || p.output !== outputName)
      continue;
    const section = barSections.indexOf(p.section);
    const previous = preferred ? barSections.indexOf(preferred.placement.section) : -1;
    if (!preferred || section < previous || (section === previous && p.index < preferred.placement.index))
      preferred = row;
  }
  return preferred ?? first;
}

function own(value, key) {
  return value != null && Object.prototype.hasOwnProperty.call(value, key) ? value[key] : undefined;
}

function record(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function resolveField(field, definitions, seen) {
  if (!record(field))
    throw new Error("Invalid settings descriptor");
  const node = Object.assign(Object.create(null), field);
  const ref = node.ref;
  if (ref !== undefined) {
    if (typeof ref !== "string" || seen.includes(ref))
      throw new Error("Invalid settings reference");
    delete node.ref;
    return resolveField(Object.assign(Object.create(null),
      resolveField(own(definitions, ref), definitions, seen.concat(ref)), node), definitions, seen);
  }
  if (node.sensitive !== undefined && typeof node.sensitive !== "boolean")
    throw new Error("Invalid sensitivity");
  switch (node.type) {
  case "List":
  case "Map":
    node.element = resolveField(node.element, definitions, seen);
    break;
  case "Record":
    node.fields = resolveFields(node.fields ?? {}, definitions, seen);
    break;
  case "String":
  case "Boolean":
  case "Integer":
  case "Real":
    break;
  default: throw new Error("Unknown settings type");
  }
  return node;
}

function resolveFields(fields, definitions, seen) {
  if (!record(fields))
    throw new Error("Invalid settings fields");
  const result = Object.create(null);
  for (const key of Object.keys(fields))
    result[key] = resolveField(fields[key], definitions, seen);
  return result;
}

function redactField(node, value, shipped) {
  const collection = node.type === "Map" || node.type === "List";
  if (node.sensitive || (collection && node.element.sensitive))
    return shipped;
  if (value === undefined || value === null)
    return value;
  if (node.type === "List")
    return Array.isArray(value) ? value.map((item, i) => redactField(node.element, item, own(shipped, i))) : undefined;
  if (node.type === "Record")
    return record(value) ? redactFields(node.fields, value, shipped) : undefined;
  if (node.type === "Map") {
    if (!record(value))
      return undefined;
    const result = Object.create(null);
    for (const key of Object.keys(value))
      result[key] = redactField(node.element, value[key], own(shipped, key));
    return result;
  }
  return typeof value === "object" || typeof value === "function" ? undefined : value;
}

function redactFields(fields, values, defaults) {
  const result = Object.create(null);
  for (const key of Object.keys(fields)) {
    const value = redactField(fields[key], own(values, key), own(defaults, key));
    if (value !== undefined)
      result[key] = value;
  }
  return result;
}

function legacySettings(values, metadata, fallback) {
  const descriptor = metadata?.settingsSchema;
  if (!record(values) || descriptor?.version !== 1)
    return fallback;
  try {
    const fields = resolveFields(descriptor.fields, descriptor.definitions ?? {}, []);
    return redactFields(fields, values, metadata.defaultSettings);
  } catch (error) {
    return fallback;
  }
}

function snapshotSettings(request, selected, needsBase, legacy, defaults) {
  if (!request)
    return Promise.resolve(legacy()).then(settings => ({base: settings, bar: settings}));
  function read(placement) {
    return new Promise(resolve => request(placement, reply => resolve(reply?.status === "ok" ? reply.settings : null)));
  }
  if (!selected)
    return read(null).then(settings => ({base: settings ?? defaults, bar: settings ?? defaults}));
  return read(selected).then(bar => {
    if (bar !== null && !needsBase)
      return {base: defaults, bar};
    return read(null).then(settings => {
      const base = settings ?? defaults;
      return {base, bar: bar ?? base};
    });
  });
}

function flattenTranslations(primary, fallback) {
  function flatten(dictionary) {
    const flat = Object.create(null);
    const depths = Object.create(null);
    function visit(node, prefix, depth) {
      if (!record(node))
        return;
      for (const [key, value] of Object.entries(node)) {
        const path = prefix ? prefix + "." + key : key;
        if (typeof value === "string") {
          if (depth >= (depths[path] ?? -1)) {
            depths[path] = depth;
            flat[path] = value;
          }
        } else {
          visit(value, path, depth + 1);
        }
      }
    }
    visit(dictionary, "", 0);
    return flat;
  }
  return Object.assign(flatten(fallback), flatten(primary));
}

function translationSnapshot(language, loaded, read) {
  if (loaded)
    return Promise.resolve(loaded.language === language ? flattenTranslations(loaded.primary, loaded.fallback) : null);
  return Promise.all([read(language), language === "en" ? null : read("en")])
    .then(([primary, fallback]) => flattenTranslations(primary, fallback));
}

function laneMetrics(theme, screenName, edge, configuredEdge) {
  const edges = ["top", "bottom", "left", "right"];
  const vertical = edges.indexOf(edge) > 1;
  const configured = edges.indexOf(configuredEdge);
  if (screenName && theme.supportsBarMetricsForEdge === true)
    return {barHeight: theme.getBarHeightForScreen(screenName, edge),
      capsuleHeight: theme.getCapsuleHeightForScreen(screenName, edge),
      barFontSize: theme.getBarFontSizeForScreen(screenName, edge)};
  if (screenName && configured !== -1 && (configured > 1) === vertical)
    return {barHeight: theme.getBarHeightForScreen(screenName),
      capsuleHeight: theme.getCapsuleHeightForScreen(screenName),
      barFontSize: theme.getBarFontSizeForScreen(screenName)};
  const thickness = (vertical ? 33 : 31) * theme.uiScaleRatio;
  return {barHeight: thickness, capsuleHeight: thickness, barFontSize: theme.fontSizeS};
}

function laneHostLayout(edge, metrics, barPlacement, lane, workArea, theme) {
  const vertical = edge === "left" || edge === "right";
  const layout = {barPosition: edge, barHeight: metrics.barHeight,
    capsuleHeight: metrics.capsuleHeight, barFontSize: metrics.barFontSize};
  const hasCapsuleFacts = typeof barPlacement?.showCapsule === "boolean" && typeof barPlacement?.showOutline === "boolean";
  const area = hasCapsuleFacts ? lane : workArea;
  layout.availableWidth = vertical ? area.height : area.width;
  if (hasCapsuleFacts) {
    layout.showCapsule = barPlacement.showCapsule;
    layout.showOutline = barPlacement.showOutline;
    if (layout.showOutline)
      layout.capsuleBorderWidth = theme.capsuleBorderWidth;
  }
  return layout;
}
