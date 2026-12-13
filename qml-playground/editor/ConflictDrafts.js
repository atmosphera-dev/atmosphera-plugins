// A file has exact source parts, plus edits and explicit choices for each part.
function parts(file) {
  return file.parts ?? [{mine: file.mine, incoming: file.incoming}];
}

function regionSides(part) {
  if (part.text !== undefined)
    return ["text"];
  return part.incoming === undefined ? ["mine"] : ["mine", "incoming"];
}

function wholeIncoming(file) {
  return file.wholeIncoming ?? file.incoming;
}

function draft(file) {
  return {file, edits: new Map((file.choices?.edits ?? []).map(([index, edits]) => [index, new Map(edits)])),
    choices: new Map(file.choices?.selected ?? [])};
}

function choices(state) {
  return {selected: Array.from(state.choices), edits: Array.from(state.edits, ([index, edits]) => [index, Array.from(edits)])};
}

function content(state, index, side) {
  const edits = state.edits.get(index);
  return edits?.has(side) ? edits.get(side) : parts(state.file)[index][side];
}

function edit(state, index, side, value) {
  const edits = state.edits.get(index) ?? new Map();
  edits.set(side, value);
  state.edits.set(index, edits);
}

function resolution(state) {
  const regions = parts(state.file);
  if (regions.some((part, i) => part.text === undefined && !state.choices.has(i)))
    return undefined;
  if (!state.file.parts)
    return content(state, 0, state.choices.get(0));
  return regions.map((part, i) => part.text ?? content(state, i, state.choices.get(i))).join("");
}
