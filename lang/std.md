# Standard library

## Defining

```clojure
(defn name args expr)
```
defines a function where `name` is an identifier, `args` is a list of identifier and `expr` is the expression executed
by the function.

```clojure
(lambda args expr)
```
returns an anonymous function with `args` a list of identifier and `expr` an expression.

```clojure
(type a)
```
returns the type of `a`.

```clojure
(boolean a)
(string a)
(number a)
```
converts `a` to another type.

```clojure
(set name value)
```
sets a variable.

```clojure
(export var1 var2...)
```
exports `var1`, `var2`...

## Integers and booleans operators
```clojure
(+ a b)
(- a b)
(* a b)
(/ a b)
(% a b)
(pow a b)
```
are the mathematical operators.

```clojure
(= a b)
(> a b)
(< a b)
(>= a b)
(<= a b)
```
are the mathematical comparison operators.

```clojure
(and a b)
(or a b)
(not a b)
(nor a b)
(nand a b)
(xor a b)
```
are the logical operators.

```clojure
(| a b)
(& a b)
(^ a b)
(~ a b)
(<< a b)
(>> a b)
```
are the bitwise operators.

## Control flow

```clojure
(if cond a b)
```
executes `a` if `(= cond true)` or b otherwise.

```clojure
(check cond a)
```
executes `a` if `(= cond true)`.
It is equivalent to `(if cond a ())`.

```clojure
(case value [cond expression])
```
executes the `expression` if `(= (cond $value) true)` or if `(= cond $value)`.
This is a generalisation of the `if`.

```clojure
(do expr1 expr2 expr3)
```
executes multiple expressions where `exprN` is an expressions.

## Lists and strings
```clojure
(append a b)
```
appends `b` to `a`.

```clojure
(prepend a b)
```
prepends `b` to `a`.

```clojure
(head a)
```
returns the first element of `a`.

```clojure
(tail a)
```
returns every element after the first one.

```clojure
(get i a)
```
returns the `i`th element of `a`.
It is more idiomatic to use `head` and `tail`.

```clojure
(len a)
```
returns the length of `a`.

```clojure
(empty? a)
```
returns `true` if a is empty.
It is equivalent to `(= (len a) 0)`.

```clojure
(map a b)
```
returns `a` mapped with `b`.

```clojure
(reduce l acc r)
```
returns `l` reduced to `acc` with `r`.

```clojure
(join a b)
```
returns `a` joined with `b`.

```clojure
(reverse a)
```
returns `a` reversed.

## Stdin, stdout and stderr
```clojure
(| a b)
(< a b)
(> a b)
(>> a b)
```
are the equivalent of `a | b`, `a < b`, `a > b` and `a >> b` in POSIX Shell.
`<<` is useless, because
```clojure
(echo "Hello
world")
```
is valid.

```
$stdout
$stderr
```
contains the content of the linked `/dev/std{out,err}`.

```
$?
$status
```
contains the exit code of the last expression executed.

```clojure
(> $stderr $stdout)
```
is equivalent to `2>&1` in POSIX Shell.

## Files
```clojure
(exists? a)
```
returns `true` if the path `a` exists.

```clojure
(kind a)
```
returns the kind of path `a` (file, folder, socket, pipe...).
