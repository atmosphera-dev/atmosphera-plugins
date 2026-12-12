function queueDraftWrite(queue, key, file, snapshot) {
  const next = queue.slice();
  for (let i = next.length - 1; i >= 0; --i) {
    const entry = next[i];
    if (entry.key !== key)
      continue;
    // Any later operation for this plugin is a barrier, even for another file.
    if (entry.kind === "draft-write" && entry.file === file) {
      next[i] = Object.assign({}, entry, {snapshot});
      return next;
    }
    break;
  }
  next.push({kind: "draft-write", key, file, snapshot});
  return next;
}
