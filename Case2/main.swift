//
//  main.swift
//  Case2
//
//  Created by Hosung.Kim on 2026.11.27.
//

import Foundation

protocol ExampleProtocol {
//    func exampleFunction()
}

extension ExampleProtocol {
    func exampleFunction() {
        print("Protocol Extension")
    }
}

class ExampleClass: ExampleProtocol {
    func exampleFunction() {
        print("ExampleClass")
    }
}

let example1: ExampleProtocol = ExampleClass()
example1.exampleFunction()

let example2: ExampleClass = ExampleClass()
example2.exampleFunction()
