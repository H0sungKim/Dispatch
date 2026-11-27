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

struct ExampleStruct: ExampleProtocol {
    func exampleFunction() {
        print("ExampleStruct")
    }
}

let example1: ExampleProtocol = ExampleStruct()
example1.exampleFunction()

let example2: ExampleStruct = ExampleStruct()
example2.exampleFunction()
