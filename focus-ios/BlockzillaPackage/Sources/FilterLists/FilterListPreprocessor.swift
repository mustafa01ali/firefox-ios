/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import Foundation

/// Resolves uBlock Origin's `!#if` / `!#else` / `!#endif` directives and drops comments,
/// so the converter only sees rules meant for a WebKit-based, mobile Safari-like engine.
public enum FilterListPreprocessor {
    /// Tokens that evaluate to true. Anything else is false.
    public static let defaultEnvironment: Set<String> = ["env_safari", "env_mobile", "adguard", "adguard_app_ios"]

    public static func rules(from text: String, environment: Set<String> = defaultEnvironment) -> [String] {
        var rules: [String] = []
        // Each entry: is this block active, and was its parent active.
        var stack: [(active: Bool, parentActive: Bool)] = []
        var active: Bool { stack.last?.active ?? true }

        text.enumerateLines { rawLine, _ in
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("!#if ") || line == "!#if" {
                let condition = String(line.dropFirst(4))
                let parent = active
                stack.append((parent && evaluate(condition, environment: environment), parent))
                return
            }
            if line.hasPrefix("!#else") {
                if let top = stack.popLast() {
                    stack.append((top.parentActive && !top.active, top.parentActive))
                }
                return
            }
            if line.hasPrefix("!#endif") {
                _ = stack.popLast()
                return
            }
            guard active, !line.isEmpty else { return }
            if line.hasPrefix("!") || line.hasPrefix("[") { return }
            if line == "#" || line.hasPrefix("# ") || line.hasPrefix("#!") { return }
            rules.append(line)
        }
        return rules
    }

    /// Evaluates expressions like `env_safari`, `!cap_html_filtering`, `(ext_ublock || adguard) && !env_mv3`.
    public static func evaluate(_ condition: String, environment: Set<String>) -> Bool {
        var parser = ConditionParser(tokens: tokenize(condition), environment: environment)
        return parser.parseOr()
    }

    private static func tokenize(_ text: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var index = text.startIndex
        func flush() {
            if !current.isEmpty { tokens.append(current); current = "" }
        }
        while index < text.endIndex {
            let char = text[index]
            let next = text.index(after: index)
            if char == "(" || char == ")" || char == "!" {
                flush(); tokens.append(String(char))
            } else if (char == "&" || char == "|"), next < text.endIndex, text[next] == char {
                flush(); tokens.append(String([char, char])); index = next
            } else if char.isWhitespace {
                flush()
            } else {
                current.append(char)
            }
            index = text.index(after: index)
        }
        flush()
        return tokens
    }

    private struct ConditionParser {
        let tokens: [String]
        let environment: Set<String>
        var position = 0

        init(tokens: [String], environment: Set<String>) {
            self.tokens = tokens
            self.environment = environment
        }

        mutating func parseOr() -> Bool {
            var value = parseAnd()
            while position < tokens.count, tokens[position] == "||" {
                position += 1
                let rhs = parseAnd()
                value = value || rhs
            }
            return value
        }

        mutating func parseAnd() -> Bool {
            var value = parseUnary()
            while position < tokens.count, tokens[position] == "&&" {
                position += 1
                let rhs = parseUnary()
                value = value && rhs
            }
            return value
        }

        mutating func parseUnary() -> Bool {
            guard position < tokens.count else { return false }
            let token = tokens[position]
            position += 1
            switch token {
            case "!":
                return !parseUnary()
            case "(":
                let value = parseOr()
                if position < tokens.count, tokens[position] == ")" { position += 1 }
                return value
            default:
                return environment.contains(token)
            }
        }
    }
}
