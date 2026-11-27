//
//  main.swift
//  Case1
//
//  Created by Hosung.Kim on 2026.11.27.
//

import Foundation

protocol ExampleProtocol {
    func exampleFunction()
}

extension ExampleProtocol {
    func exampleFunction() {
        print("Protocol Extension")
    }
}

class ExampleSuperClass: ExampleProtocol {
    
}

class ExampleSubClass: ExampleSuperClass {
    func exampleFunction() {
        print("ExampleSubClass")
    }
}

let example1: ExampleProtocol = ExampleSubClass()
example1.exampleFunction()

let example2: ExampleSuperClass = ExampleSubClass()
example2.exampleFunction()

let example3: ExampleSubClass = ExampleSubClass()
example3.exampleFunction()
