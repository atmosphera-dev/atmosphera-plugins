.pragma library

// Only use the native route while the original overlay is still usable.
// Refusal by a live window is final; the Main overload is for nonvisual work.
function showCompletion(api, item, viewCurrent, options) {
    if (viewCurrent && item?.visible)
        return api?.showToast?.(item, options) ?? false
    return api?.showToast?.(options) ?? false
}

function showViewCompletion(api, admitted, visible, generation, item, policy, options) {
    const current = admitted && visible && admitted.generation === generation
        && admitted.item === item && admitted.policy === policy
    return showCompletion(api, admitted?.item, current, options)
}
