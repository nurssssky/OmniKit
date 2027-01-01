private func frameOfView(_ view: UIView, in referenceView: UIView) -> CGRect? {
    if view === referenceView {
        return referenceView.bounds
    }
    guard let sourceWindow = view.window,
          let targetWindow = referenceView.window,
          sourceWindow === targetWindow else {
        return nil
    }
    return view.convert(view.bounds, to: referenceView)
}

public extension UIPopoverPresentationControllerSourceItem {
    func frame(in referenceView: UIView) -> CGRect? {
        if let view = self as? UIView {
            return frameOfView(view, in: referenceView)
        }
        if let guide = self as? UILayoutGuide {
            guard let owning = guide.owningView,
                  let sourceWindow = owning.window,
                  let targetWindow = referenceView.window,
                  sourceWindow === targetWindow else {
                return nil
            }
            return owning.convert(guide.layoutFrame, to: referenceView)
        }
        if let item = self as? UIBarButtonItem, let custom = item.customView {
            return frameOfView(custom, in: referenceView)
        }
        let viewSelector = NSSelectorFromString("view")
        if let object = self as? NSObject,
           object.responds(to: viewSelector),
           let backing = object.perform(viewSelector)?.takeUnretainedValue() as? UIView {
            return frameOfView(backing, in: referenceView)
        }
        return nil
    }
}
