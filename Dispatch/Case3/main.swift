//
//  main.swift
//  Case3
//
//  Created by Hosung.Kim on 2026.11.27.
//

import Foundation

class ExampleSuperClass {
    func exampleFunction(value: Int = 10) {
        print("ExampleSuperClass:", value)
    }
}

class ExampleSubClass: ExampleSuperClass {
    override func exampleFunction(value: Int = 20) {
        print("ExampleSubClass:", value)
    }
}

let example1: ExampleSuperClass = ExampleSubClass()
example1.exampleFunction()

let example2: ExampleSubClass = ExampleSubClass()
example2.exampleFunction()
