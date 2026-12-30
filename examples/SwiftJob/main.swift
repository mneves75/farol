func check(_ name: String, _ passed: Bool) {
    guard passed else { fatalError(name) }
    print("PASS " + name)
}

let values = [2, 3, 5]
check("sum", values.reduce(0, +) == 10)
check("reverse", Array(values.reversed()) == [5, 3, 2])
