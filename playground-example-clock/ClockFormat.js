.pragma library

function insertToken(text, cursor, token) {
  const insertion = token + " ";
  return {text: text.slice(0, cursor) + insertion + text.slice(cursor), cursor: cursor + insertion.length};
}
