.pragma library

function identity(session) {
  return JSON.stringify([session.key, session.tip]);
}

function open(sessions, session, create) {
  const id = identity(session);
  const existing = sessions.get(id);
  if (existing)
    return existing;
  const editor = create(session);
  if (editor)
    sessions.set(id, editor);
  return editor;
}

function release(sessions, editor) {
  const id = identity(editor.session);
  if (sessions.get(id) !== editor)
    return false;
  return sessions.delete(id);
}

function releaseAll(sessions, dispose) {
  const editors = Array.from(sessions.values());
  sessions.clear();
  for (const editor of editors)
    dispose(editor);
}
