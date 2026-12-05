function oppositeBarEdge(edge) {
    switch (edge) {
    case "left": return "right";
    case "right": return "left";
    case "bottom": return "top";
    default: return "bottom";
    }
}
