# Swift Method Dispatch Deep Dive
함수 호출이 발생하면 Swift는 실행할 함수의 구현을 결정해야 한다. Swift의 Method Dispatch는 실행할 함수의 구현을 결정할 수 있는 시점에 따라 Static Dispatch, Dynamic Dispatch 두 가지 방식으로 나뉜다.
# Static Dispatch
Static Dispatch는 컴파일 타임에 실행할 함수의 구현을 결정하는 방식이다.
호출할 함수의 구현이 컴파일 타임에 확정되어 있기 때문에 컴파일러는 어떤 구현을 실행해야 하는지 미리 알고 있다.
이처럼 호출 대상이 미리 결정되어 있다는 특성은 컴파일러가 Inlining이나 Generic Specialization과 같은 최적화를 수행하는 데 유리하다. [[2](#ref-2)]
# Dynamic Dispatch
반면 Dynamic Dispatch는 런타임에 실행할 함수의 구현을 결정하는 방식이다.
컴파일 타임에는 실행할 구현을 확정할 수 없으며, 런타임에 적절한 구현을 찾아 호출한다.
이 과정에서 호출 대상을 찾기 위한 추가적인 간접 참조 비용이 발생할 수 있고 Inlining과 같은 컴파일러 최적화도 제한될 수 있다.
하지만 이러한 비용에도 불구하고 Dynamic Dispatch는 다형성과 같은 강력한 추상화 기능을 제공한다. [[1](#ref-1)]
Dynamic dispatch가 사용되는 호출에는 구체적인 구현을 알 수 없는 Opaque Function Values를 호출하는 경우, override 가능한 class method를 호출하는 경우, protocol에 선언된 requirement 호출하는 경우, Objective-C Method나 C++ Virtual Method를 호출하는 경우가 있다. 이외의 호출은 Static dispatch를 사용한다. [[2](#ref-2)]
그렇다면 Swift는 런타임에 어떤 방식으로 호출할 구현을 찾아낼까? Virtual Method Table과 Protocol Witness Table은 대표적인 방법이다.
## Virtual Method Table (V-Table)
V-Table은 Class의 Method Dispatch를 위해 사용되는 테이블이다.
Class의 Method는 SubClass에서 Override될 수 있다. 따라서 SuperClass 타입으로 Method를 호출하더라도 실제 인스턴스가 어떤 SubClass인지에 따라 실행해야 하는 구현이 달라질 수 있다.
이처럼 런타임에 실제 인스턴스의 타입을 기준으로 호출할 구현을 결정하기 위해 Swift는 V-Table을 사용한다.
Class의 Override 가능한 메서드들은 V-Table에 등록되며 런타임에는 해당 Table을 통해 실제 호출할 구현을 찾는다.
## Protocol Witness Table (PWT)
Protocol Witness Table은 Protocol Conformance를 통해 구현된 Method를 찾기 위해 사용되는 테이블이다.
Protocol은 특정 기능을 요구하는 Requirement를 정의할 수 있으며, Type은 해당 Protocol을 채택하고 Requirement를 구현함으로써 Conformance를 만족한다.
이때 Swift는 Protocol을 채택한 Type이 어떤 구현으로 각 Requirement를 만족하는지 Witness Table에 기록한다.
Protocol Requirement를 호출하면 해당 Conformance의 Witness Table을 통해 실제 구현을 찾아 호출한다. 이를 통해 서로 다른 Type이 동일한 Protocol을 채택하더라도 각 Type에 맞는 구현을 실행할 수 있다.
# Interesting Dispatch Cases
앞서 살펴본 것처럼 Swift는 호출 대상과 선언 방식에 따라 서로 다른 Dispatch 방식을 사용한다.
하지만 실제 코드를 작성하다 보면 직관적으로 이해하기 어려운 상황을 마주하게 된다. 이번에는 몇 가지 흥미로운 Dispatch 사례들을 소개하고 SIL(Swift Intermediate Language) 분석을 통해 컴파일러가 실제로 어떤 방식으로 Method를 호출하는지 확인하여 왜 그렇게 동작하는지 살펴보려고 한다.
각 Case의 소스코드와 SIL은 [HosungKim/Dispatch](https://github.com/H0sungKim/Dispatch)에서 확인할 수 있다.
## Protocol Extension vs Implementation
```Swift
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
```
Protocol requirements가 아닌 Method가 Protocol Extension에만 정의되어 있고, 해당 Protocol을 채택한 Type에서 동일한 이름의 Method를 구현하면 어떤 일이 발생할까?
example1과 example2 모두 실제 Instance의 타입은 ExampleClass이다. 하지만 선언된 타입은 각각 ExampleProtocol과 ExampleClass로 서로 다르다.
ExampleClass에서 exampleFunction()을 구현해줬기 때문에 Protocol Extension의 구현 내용을 대체하고 ExampleClass의 구현이 실행되어야 하는 것이 자연스러워 보인다.
하지만 실제 실행 결과는 다음과 같다.
```
Protocol Extension
ExampleClass
```
흥미롭게도 ExampleProtocol로 선언한 example1에서는 Protocol Extension의 구현이 실행된다. 반면 ExampleClass로 선언한 example2에서는 ExampleClass의 구현이 실행된다.
이러한 차이가 발생하는 이유는 exampleFunction()이 Protocol에 선언된 requirement가 아니라 extension에만 정의된 Method기 때문이다.
Protocol Requirement로 선언되지 않은 Method는 Protocol Witness Table에 등록되지 않는다. 따라서 Protocol Existential을 통해 호출하더라도 Protocol의 Witness Table을 통한 Dynamic Dispatch가 발생하지 않는다.
대신 컴파일러는 Protocol Extension에 정의된 구현을 직접 참조하는 Static Dispatch를 수행한다.
이러한 동작은 SIL에서도 확인할 수 있다.
```
// function_ref ExampleProtocol.exampleFunction()
%10 = function_ref @(extension in main):main.ExampleProtocol.exampleFunction() -> () : $@convention(method) <τ_0_0 where τ_0_0 : ExampleProtocol> (@in_guaranteed τ_0_0) -> () // user: %11
%11 = apply %10<@opened("030BF8CA-EC80-11F1-8FED-CE71D08F0F0B", any ExampleProtocol) Self>(%9) : $@convention(method) <τ_0_0 where τ_0_0 : ExampleProtocol> (@in_guaranteed τ_0_0) -> () // type-defs: %9
```
SIL에서 function_ref는 호출할 함수의 구현을 직접 참조하는 Instruction이다.
위 코드를 보면 ExampleProtocol Extension에 정의된 exampleFunction()을 직접 참조하고 있다. 즉 Protocol Witness Table을 통해 구현을 검색하는 것이 아니라 컴파일 타임에 호출할 구현이 결정되어 있는 Static Dispatch로 처리하고 있는 것이다.
example1은 ExampleProtocol로 선언되어 있으므로 ExampleProtocol의 exampleFunction() 구현이 호출되는 것이다.
반면 ExampleClass로 선언된 example2는 어떻게 처리될까?
```
%18 = load %13                                  // users: %19, %20
%19 = class_method %18, #ExampleClass.exampleFunction : (ExampleClass) -> () -> (), $@convention(method) (@guaranteed ExampleClass) -> () // user: %20
%20 = apply %19(%18) : $@convention(method) (@guaranteed ExampleClass) -> ()
```
이번에는 function_ref가 아닌 class_method Instruction을 사용하는 것을 확인할 수 있다.
class_method는 Class의 V-Table을 통해 호출할 Method의 구현을 찾는 Dynamic Dispatch를 나타낸다.
example2는 ExampleClass로 선언되어 있으므로 런타임에 V-Table을 조회하여 ExampleClass의 exampleFunction() 구현을 찾아 호출한다.
```
sil_vtable ExampleClass {
  #ExampleClass.exampleFunction: (ExampleClass) -> () -> () : @main.ExampleClass.exampleFunction() -> ()    // ExampleClass.exampleFunction()
  #ExampleClass.init!allocator: (ExampleClass.Type) -> () -> ExampleClass : @main.ExampleClass.__allocating_init() -> main.ExampleClass    // ExampleClass.__allocating_init()
  #ExampleClass.deinit!deallocator: @main.ExampleClass.__deallocating_deinit    // ExampleClass.__deallocating_deinit
}

sil_witness_table hidden ExampleClass: ExampleProtocol module main {
}
```
ExampleClass의 V-Table에는 exampleFunction이 등록되어 있다. 반면 ExampleClass의 ExampleProtocol Witness Table은 비어있다.
이는 exampleFunction()이 Protocol Requirement가 아니기 때문에 Witness Table에 등록되지 않기 때문이다.
여기서 중요한 점은 Protocol Extension에만 정의된 Method와 Protocol Requirement로 정의된 Method가 서로 다른 방식으로 처리된다는 것이다.
Protocol Extension에만 정의된 Method는 Protocol Existential을 통해 호출하더라도 Protocol Witness Table을 검색하는 Dynamic Dispatch가 발생하지 않고 Static Dispatch를 하게 된다.
반면 Protocol Requirement로 선언된 Method는 Conformance의 Witness Table을 통해 실제 구현을 찾는다.
Protocol을 채택한 Type에서 동일한 이름의 Method를 구현하더라도 이를 Protocol Extension의 Method의 Override라고 볼 수 없다. 두 Method는 서로 다른 별개의 구현이며 호출 시 사용되는 정적 타입에 따라 서로 다른 구현이 선택된다.
결국 Protocol Extension에 정의된 Method를 Protocol Existential을 통해 호출할 때는 해당 Method가 Protocol Requirement로 선언되었는지 여부가 Dispatch 방식과 실제 구현을 결정하는 중요한 기준이 된다.
이와 관련하여 Swift Forum에서도 Protocol Extension에 정의된 Method의 Static Dispatch 동작과 관련된 다양한 논의가 이어져 왔다. [[3](#ref-3), [4](#ref-4), [5](#ref-5), [6](#ref-6), [7](#ref-7)]
## Protocol Extension vs Class Inheritance
```Swift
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
```
Protocol Requirement에 대한 기본 구현이 Protocol Extension에 정의되어 있다.
이를 채택한 상위 클래스가 별도로 구현하지 않고 해당 기본 구현을 사용하는 상태에서 하위 클래스가 동일한 이름의 Method를 선언하면 어떤 일이 발생할까?
example1, example2, example3는 모두 실제 Instance의 타입은 ExampleSubClass이다. 따라서 어떤 타입으로 참조하더라도 셋 모두 ExampleSubClass의 구현이 실행되는 것이 자연스러워 보인다.
하지만 실제 실행 결과는 다음과 같다.
```
Protocol Extension
Protocol Extension
ExampleSubClass
```
ExampleProtocol로 선언된 example1뿐만 아니라 ExampleSuperClass로 선언된 example2에서도 ExampleSubClass의 구현이 호출되지 않고 Protocol Extension의 기본 구현이 실행된다.
ExampleSubClass로 선언된 example3에서만 ExampleSubClass의 구현이 호출된다.
왜 이런 차이가 발생하는 것일까?
핵심은 ExampleSuperClass가 ExampleProtocol을 채택하는 시점에 생성된 Protocol Conformance가 ExampleSubClass에 상속된다는 점이다.
ExampleSuperClass는 ExampleProtocol의 Requirement인 exampleFunction()을 직접 구현하지 않았으므로 Protocol Extension의 기본 구현을 사용하여 Conformance를 만족한다.
이때 생성된 ExampleSuperClass의 Protocol Witness Table에는 exampleFunction()의 Witness로 Protocol Extension의 기본 구현이 등록된다.
이후 ExampleSubClass는 ExampleSuperClass를 상속하면서 해당 Protocol Conformance도 함께 상속한다.
중요한 점은 ExampleSubClass가 상속 과정에서 새로운 Protocol Conformance를 생성하는 것이 아니라 기존 ExampleSuperClass의 Conformance를 재사용한다는 것이다.
한편 ExampleSubClass에서 새롭게 선언한 exampleFunction()은 Class의 V-Table에 별도의 Method로 등록된다.
ExampleSuperClass에는 exampleFunction()이 V-Table에 존재하지 않으므로 ExampleSubClass의 구현은 ExampleSuperClass의 Method를 Override한 것이 아니고 할 수 조차 없다.
결과적으로 ExampleSubClass에는 동일한 이름의 Method가 서로 다른 경로로 존재하게 된다. Protocol Witness Table에는 ExampleSuperClass가 채택한 Protocol Conformance를 상속한 것이므로 Protocol Extension의 기본구현이 있고 V-Table에는 ExampleSubClass가 새롭게 선언한 exampleFunction() 구현이 있다.
이 때문에 example1, example2, example3가 각각 어떤 타입으로 선언되었는지에 따라 다른 구현이 호출되는 것이다.
이제 실제로 컴파일러가 어떤 방식으로 Method를 호출하는지 SIL을 통해 확인해보자.
```
sil_vtable ExampleSuperClass {
  #ExampleSuperClass.init!allocator: (ExampleSuperClass.Type) -> () -> ExampleSuperClass : @main.ExampleSuperClass.__allocating_init() -> main.ExampleSuperClass    // ExampleSuperClass.__allocating_init()
  #ExampleSuperClass.deinit!deallocator: @main.ExampleSuperClass.__deallocating_deinit    // ExampleSuperClass.__deallocating_deinit
}

sil_vtable ExampleSubClass {
  #ExampleSuperClass.init!allocator: (ExampleSuperClass.Type) -> () -> ExampleSuperClass : @main.ExampleSubClass.__allocating_init() -> main.ExampleSubClass [override]    // ExampleSubClass.__allocating_init()
  #ExampleSubClass.exampleFunction: (ExampleSubClass) -> () -> () : @main.ExampleSubClass.exampleFunction() -> ()    // ExampleSubClass.exampleFunction()
  #ExampleSubClass.deinit!deallocator: @main.ExampleSubClass.__deallocating_deinit    // ExampleSubClass.__deallocating_deinit
}

sil_witness_table hidden ExampleSuperClass: ExampleProtocol module main {
  method #ExampleProtocol.exampleFunction: <Self where Self : ExampleProtocol> (Self) -> () -> () : @protocol witness for main.ExampleProtocol.exampleFunction() -> () in conformance main.ExampleSuperClass : main.ExampleProtocol in main    // protocol witness for ExampleProtocol.exampleFunction() in conformance ExampleSuperClass
}
```
ExampleSuperClass의 V-Table을 보면 exampleFunction()이 존재하지 않는다. ExampleSuperClass가 해당 Method를 직접 구현하지 않고 Protocol Extension의 기본 구현을 사용하기 때문이다. Protocol Extension에 정의된 기본 구현은 Class가 선언한 Method가 아니므로 V-Table에 등록되지 않는다.
반면 ExampleSubClass는 exampleFunction()을 새롭게 선언했기 때문에 해당 Method가 자신의 V-Table에 추가된다. 이 Method는 상위 클래스의 Method를 Override한 것이 아니라 새롭게 선언한 Method이다.
ExampleSuperClass의 Witness Table에는 ExampleProtocol.exampleFunction()에 대응하는 Witness가 존재한다. 이는 ExampleSuperClass가 Protocol Extension의 기본 구현을 통해 Protocol Conformance를 만족하고 있기 때문이다. ExampleSubClass는 이 Protocol Conformance를 상속하므로 exampleFunction()을 새롭게 구현하더라도 기존 Witness Table의 내용은 변경되지 않는다. 새롭게 선언한 exampleFunction()은 Protocol Requirement의 Witness를 대체하는 것이 아니라 별개의 Method로서 ExampleSubClass의 V-Table에 추가된다.
결과적으로 ExampleSubClass는 동일한 이름의 exampleFunction()을 서로 다른 Dispatch 경로에 각각 갖게 된다. Witness Table에서는 Protocol Extension의 기본 구현을 사용하고 V-Table에서는 ExampleSubClass에 새롭게 선언된 구현을 사용한다. 두 구현은 이름만 같을 뿐 서로 Override 관계가 아니다.
ExampleSubClass의 exampleFunction()은 실제로 override func exampleFunction()으로 선언할 수 없다. 상위 클래스인 ExampleSuperClass의 V-Table에 exampleFunction()이 존재하지 않기 때문이다.
```
%9 = open_existential_addr immutable_access %3 to $*@opened("F19D3C50-EA01-11F1-9798-CE71D08F0F0B", any ExampleProtocol) Self // users: %11, %11, %10
%10 = witness_method $@opened("F19D3C50-EA01-11F1-9798-CE71D08F0F0B", any ExampleProtocol) Self, #ExampleProtocol.exampleFunction : <Self where Self : ExampleProtocol> (Self) -> () -> (), %9 : $*@opened("F19D3C50-EA01-11F1-9798-CE71D08F0F0B", any ExampleProtocol) Self : $@convention(witness_method: ExampleProtocol) <τ_0_0 where τ_0_0 : ExampleProtocol> (@in_guaranteed τ_0_0) -> () // type-defs: %9; user: %11
%11 = apply %10<@opened("F19D3C50-EA01-11F1-9798-CE71D08F0F0B", any ExampleProtocol) Self>(%9) : $@convention(witness_method: ExampleProtocol) <τ_0_0 where τ_0_0 : ExampleProtocol> (@in_guaranteed τ_0_0) -> () // type-defs: %9
```
example1의 정적 타입은 ExampleProtocol이다. 따라서 메소드 호출은 Protocol Requirement를 통해 이루어진다.
witness_method는 Protocol Witness Table을 통해 호출할 Method의 구현을 가져오는 Instruction이다. 실제 Instance 타입은 ExampleSubClass지만 해당 Instance가 사용하는 Protocol Conformance는 ExampleSuperClass로부터 상속받은 것이다. 따라서 Witness Table을 통해 선택되는 구현은 ExampleSubClass에서 새롭게 선언한 Method가 아니라 Protocol Extension의 기본 구현이다.
```
// function_ref ExampleProtocol.exampleFunction()
%22 = function_ref @(extension in main):main.ExampleProtocol.exampleFunction() -> () : $@convention(method) <τ_0_0 where τ_0_0 : ExampleProtocol> (@in_guaranteed τ_0_0) -> () // user: %23
%23 = apply %22<ExampleSuperClass>(%20) : $@convention(method) <τ_0_0 where τ_0_0 : ExampleProtocol> (@in_guaranteed τ_0_0) -> ()
```
example2의 정적 타입은 ExampleSuperClass이다. ExampleSuperClass는 ExampleProtocol을 채택했지만 Requirement인 exampleFunction()을 직접 구현하지 않고 Protocol Extension의 기본 구현을 사용하고 있다.
따라서 ExampleSuperClass에는 exampleFunction()에 해당하는 Method가 없고 V-Table에도 등록되어 있지 않다.
한편 ExampleSuperClass의 Protocol Conformance에는 exampleFunction()의 Witness로 Protocol Extension의 기본 구현이 등록되어 있다. 컴파일러는 ExampleSuperClass의 정적 타입을 통해 해당 Conformance와 Witness를 컴파일 타임에 확인할 수 있다.
따라서 런타임에 Witness Table을 조회할 필요 없이 Protocol Extension에 정의된 exampleFunction()을 직접 참조하는 Static Dispatch를 수행한다.
그래서 function_ref가 사용된 것이다.
```
%32 = class_method %31, #ExampleSubClass.exampleFunction : (ExampleSubClass) -> () -> (), $@convention(method) (@guaranteed ExampleSubClass) -> () // user: %33
%33 = apply %32(%31) : $@convention(method) (@guaranteed ExampleSubClass) -> ()
```
example3의 정적 타입은 ExampleSubClass이다.
ExampleSubClass에는 exampleFunction()이 Class Method로 직접 선언되어 있으므로 이번에는 class_method가 사용되어 V-Table을 통해 ExampleSubClass에 선언된 exampleFunction() 구현을 호출하는 것이다.

그렇다면 이러한 동작은 Swift의 의도된 설계일까, 아니면 버그일까?
이 현상은 Swift 개발자 커뮤니티에서 오랫동안 논의되어 온 주제다. Swift Issue SR-103 [[8](#ref-8)]에서는 Protocol Extension의 기본 구현을 SubClass에서 Override할 수 없는 이 현상을 버그로 보고하여 현재까지도 Open 상태로 남아 있다. 여러 유사한 Issue들이 지속적으로 중복으로 보고될 정도로 오랫동안 혼란을 줬던 주제이기도 하다.
Swift Forums에서도 관련 논의들을 찾아볼 수 있다. [[9](#ref-9), [10](#ref-10), [11](#ref-11), [12](#ref-12)]
특히 이 중 Why does Swift favor protocol extension implementation over witness implementation? [[9](#ref-9)]는 주목할 만한 논의이다.
해당 논의에서는 Apple의 Swift team이자 Compiler 개발자이고 Swift Issue SR-103 [[8](#ref-8)]의 Assignee인 Slava Pestov가 직접 해당 현상에 대해 답변했다.
그의 답변은 다음과 같다.
It’s not really a bug but rather a consequence of how protocol conformances work, but we should probably emit a warning in this situation.
즉 이 현상은 엄밀히 말하면 Bug라기보다는 Protocol Conformance가 동작하는 방식에서 비롯된 결과라는 것이다. 다만 개발자가 의도하지 않은 동작을 만들 가능성이 있으므로 Warning을 출력하는 것이 좋겠다고 언급했다.
그렇다면 이 현상을 단순히 Bug라고 정의할 수 있을까?
Swift Issue SR-103는 여전히 Bug로 분류되어 있으며 현재까지 해결되지 않고 open 상태로 남아있지만 Slava Pestov의 설명처럼 근본적인 원인은 Protocol Conformance의 동작 방식에 있다.
따라서 현재의 동작을 단순히 구현 오류라기보다는 Swift의 Protocol Conformance 설계에서 비롯된 제약으로 이해하는 것이 더 적절해 보인다.
## Default Argument
```Swift
class ExampleSuperClass {
    func exampleFunction(value: String = "ExampleSuperClass") {
        print("ExampleSuperClass:", value)
    }
}

class ExampleSubClass: ExampleSuperClass {
    override func exampleFunction(value: String = "ExampleSubClass") {
        print("ExampleSubClass:", value)
    }
}

let example1: ExampleSuperClass = ExampleSubClass()
example1.exampleFunction()

let example2: ExampleSubClass = ExampleSubClass()
example2.exampleFunction()
```
위 코드는 SuperClass와 SubClass가 동일한 Method를 Override하면서 서로 다른 Default Argument를 지정한 사례다.
실행 결과는 다음과 같다.
```
ExampleSubClass: ExampleSuperClass
ExampleSubClass: ExampleSubClass
```
흥미로운 점은 example1의 경우 실제 실행되는 Method의 구현은 ExampleSubClass의 것이지만 전달되는 Default Argument는 ExampleSuperClass에서 가져온다는 것이다.
이러한 현상을 이해하려면 Method의 구현을 선택하는 과정과 Default Argument를 결정하는 과정이 서로 다르다는 점을 알아야 한다.
Default Argument는 Method 구현에 포함되어 런타임에 동적으로 선택되는 값이 아니다. Default Argument는 컴파일 타임에 정적 타입을 기준으로 결정되어 Static Dispatch된다.
따라서 ExampleSuperClass로 선언된 example1은 ExampleSuperClass의 Default Argument를 사용하고 ExampleSubClass로 선언된 example2는 ExampleSubClass의 Default Argument를 사용하는 것이다.
```
// function_ref default argument 0 of ExampleSuperClass.exampleFunction(value:)
%10 = function_ref @default argument 0 of main.ExampleSuperClass.exampleFunction(value: Swift.String) -> () : $@convention(thin) () -> @owned String // user: %11
%11 = apply %10() : $@convention(thin) () -> @owned String // users: %14, %13
%12 = class_method %9, #ExampleSuperClass.exampleFunction : (ExampleSuperClass) -> (String) -> (), $@convention(method) (@guaranteed String, @guaranteed ExampleSuperClass) -> () // user: %13
%13 = apply %12(%11, %9) : $@convention(method) (@guaranteed String, @guaranteed ExampleSuperClass) -> ()
```
실제로 SIL을 확인해보면 Default Argument는 function_ref로 ExampleSuperClass.exampleFunction(value:)의 Default Argument를 직접 참조하고 있다.
즉 Default Argument는 정적 타입인 ExampleSuperClass를 기준으로 결정되어 Static Dispatch된다.
반면 실제 Method 구현을 호출하는 부분에서는 class_method가 사용된다. 이는 Class의 V-Table을 통해 런타임에 실제 호출할 구현을 찾는 Dynamic Dispatch다.
따라서 실제 Instance가 ExampleSubClass이므로 Override된 ExampleSubClass의 Method가 실행되지만 인자로 전달되는 Default Argument는 ExampleSuperClass의 값이 사용된다.
```
// function_ref default argument 0 of ExampleSubClass.exampleFunction(value:)
%22 = function_ref @default argument 0 of main.ExampleSubClass.exampleFunction(value: Swift.String) -> () : $@convention(thin) () -> @owned String // user: %23
%23 = apply %22() : $@convention(thin) () -> @owned String // users: %26, %25
%24 = class_method %21, #ExampleSubClass.exampleFunction : (ExampleSubClass) -> (String) -> (), $@convention(method) (@guaranteed String, @guaranteed ExampleSubClass) -> () // user: %25
%25 = apply %24(%23, %21) : $@convention(method) (@guaranteed String, @guaranteed ExampleSubClass) -> ()
```
example2 역시 동일한 구조를 가진다.
Default Argument는 function_ref를 통해 ExampleSubClass의 구현을 직접 참조하고 있으며 실제 Method 호출은 class_method를 통해 이루어진다.
마지막으로 두 Class의 V-Table을 비교해 보면 Method Override가 어떻게 이루어지는지도 확인할 수 있다.
```
sil_vtable ExampleSuperClass {
  #ExampleSuperClass.exampleFunction: (ExampleSuperClass) -> (String) -> () : @main.ExampleSuperClass.exampleFunction(value: Swift.String) -> ()    // ExampleSuperClass.exampleFunction(value:)
  #ExampleSuperClass.init!allocator: (ExampleSuperClass.Type) -> () -> ExampleSuperClass : @main.ExampleSuperClass.__allocating_init() -> main.ExampleSuperClass    // ExampleSuperClass.__allocating_init()
  #ExampleSuperClass.deinit!deallocator: @main.ExampleSuperClass.__deallocating_deinit    // ExampleSuperClass.__deallocating_deinit
}

sil_vtable ExampleSubClass {
  #ExampleSuperClass.exampleFunction: (ExampleSuperClass) -> (String) -> () : @main.ExampleSubClass.exampleFunction(value: Swift.String) -> () [override]    // ExampleSubClass.exampleFunction(value:)
  #ExampleSuperClass.init!allocator: (ExampleSuperClass.Type) -> () -> ExampleSuperClass : @main.ExampleSubClass.__allocating_init() -> main.ExampleSubClass [override]    // ExampleSubClass.__allocating_init()
  #ExampleSubClass.deinit!deallocator: @main.ExampleSubClass.__deallocating_deinit    // ExampleSubClass.__deallocating_deinit
}
```
ExampleSubClass의 V-Table을 보면 ExampleSuperClass의 exampleFunction 구현이 ExampleSubClass.exampleFunction(value: Swift.String) -> ()로 대체되어 override하고 있다.
이러한 Default Argument의 Dispatch 동작 역시 Swift Forums에서 여러 차례 논의된 바 있다. [[13](#ref-13), [14](#ref-14), [15](#ref-15)]
# References
<a id="ref-1"></a>1. Understanding Swift Performance. WWDC (2016). https://developer.apple.com/videos/play/wwdc2016/416/
<a id="ref-2"></a>2. Explore Swift performance. WWDC (2024). https://developer.apple.com/videos/play/wwdc2024/10217/
<a id="ref-3"></a>3. WWDC24 Explore Swift performance: Protocol conformance and static dispatch. Swift Forums (2024). https://forums.swift.org/t/wwdc24-explore-swift-performance-protocol-conformance-and-static-dispatch/72674<!--Protocol Extension에서 요구사항 아닌 함수 항상 static dispatch인 것-->
<a id="ref-4"></a>4. Proposal: Universal dynamic dispatch for method calls. Swift Forums (2015). https://forums.swift.org/t/proposal-universal-dynamic-dispatch-for-method-calls/237
<a id="ref-5"></a>5. Drafting a proposal: Make conflicting with protocol extension methods an error. Swift Forums (2015). https://forums.swift.org/t/drafting-a-proposal-make-conflicting-with-protocol-extension-methods-an-error/571
<a id="ref-6"></a>6. Bridging the gap between protocols and protocol extensions. Swift Forums (2016). https://forums.swift.org/t/bridging-the-gap-between-protocols-and-protocol-extensions/988
<a id="ref-7"></a>7. [summary] Protocol extension method dispatch - was [Static Dispatch Pitfalls]. Swift Forums (2016). https://forums.swift.org/t/summary-protocol-extension-method-dispatch-was-static-dispatch-pitfalls/2724
<a id="ref-8"></a>8. [SR-103] Protocol Extension: function's implementation cannot be overridden by a subclass #42725. Swift GitHub Issue (2015). https://github.com/swiftlang/swift/issues/42725
<a id="ref-9"></a>9. Why does Swift favor protocol extension implementation over witness implementation?. Swift Forums (2024). https://forums.swift.org/t/why-does-swift-favor-protocol-extension-implementation-over-witness-implementation/69573<!--Slava_Pestov가 버그 아니라고 답변-->
<a id="ref-10"></a>10. Gotcha when overriding an extension method. Swift Forums (2021). https://forums.swift.org/t/gotcha-when-overriding-an-extension-method/50053<!-- Protocol Extension and Inheritence 2021년 제보글-->
<a id="ref-11"></a>11. Can extension-original members of a protocol be overridden?. Swift Forums (2018). https://forums.swift.org/t/can-extension-original-members-of-a-protocol-be-overridden/10265<!--Overloading vs Shadowing-->
<a id="ref-12"></a>12. Default Protocol Implementation Inheritance Behaviour - The current situation and what/if anything should be done about it. Swift Forums (2019). https://forums.swift.org/t/default-protocol-implementation-inheritance-behaviour-the-current-situation-and-what-if-anything-should-be-done-about-it/28049
<a id="ref-13"></a>13. [Pitch] Allow default parameter overrides. Swift Forums (2018). https://forums.swift.org/t/pitch-allow-default-parameter-overrides/10673
<a id="ref-14"></a>14. Creating an object by passing a metatype to a generic function uses the default parameter values of the base class’ init. Swift Forums (2018). https://forums.swift.org/t/creating-an-object-by-passing-a-metatype-to-a-generic-function-uses-the-default-parameter-values-of-the-base-class-init/12508
<a id="ref-15"></a>15. Struct default value does not default as expected. Swift Forums (2024). https://forums.swift.org/t/struct-default-value-does-not-default-as-expected/72607
<a id="ref-16"></a>16. Need Help Understanding Protocols and Generics. Swift Forums (2020). https://forums.swift.org/t/need-help-understanding-protocols-and-generics/37564
<a id="ref-17"></a>17. SwiftMethodDispatch. fiveze (2018). https://github.com/fiveze/SwiftMethodDispatch
<a id="ref-18"></a>18. Method Dispatch 발표자료. jeonyeohun tistory (2021). https://jeonyeohun.tistory.com/343
