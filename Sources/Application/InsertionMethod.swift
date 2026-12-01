/// Adapter evidence is scoped to the captured field. Unknown hosts use live AX observations.
public enum InsertionMethod {
    case direct, paste

    public static func choose(preferred: Self?, directWriteReported: Bool, webContent: Bool = false) -> Self {
        preferred ?? (directWriteReported && !webContent ? .direct : .paste)
    }
}
