extension Set {
  /// Membership as a settable Boolean, so a checkbox can bind to whether an
  /// element is in the set: `$model.included[contains: path]`.
  subscript(contains member: Element) -> Bool {
    get { contains(member) }
    set {
      if newValue {
        insert(member)
      } else {
        remove(member)
      }
    }
  }
}
