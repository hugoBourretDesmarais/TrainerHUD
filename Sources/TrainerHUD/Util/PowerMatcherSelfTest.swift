import Foundation

enum PowerMatcherSelfTest {
    static func run() -> Bool {
        var failures = 0
        func check(_ name: String, _ condition: Bool) {
            if condition { print("ok   power matcher \(name)") }
            else { failures += 1; print("FAIL power matcher \(name)") }
        }

        for bias in [-12, 12] {
            var matcher = PowerMatcher()
            var commands = Array(repeating: 258, count: 5)
            var actual = 258.0 + Double(bias)
            var lastChange = -100
            var previous = 258
            var tail: [Double] = []
            let noise = [-3, 1, 3, -1, 0, 2, -2]
            var rateOK = true
            var settledOK = true
            for second in 0...120 {
                let delayed = commands.removeFirst()
                actual += (Double(delayed + bias) - actual) * 0.35
                let measured = Int(actual.rounded()) + noise[second % noise.count]
                let command = matcher.update(target: 258, pedalWatts: measured, cadence: 85, now: Double(second))
                commands.append(command)
                if second < 10 && command != 258 { settledOK = false }
                if command != previous {
                    if abs(command - previous) > 2 || second - lastChange < 5 { rateOK = false }
                    lastChange = second
                }
                previous = command
                if second >= 80 { tail.append(actual) }
            }
            check("bias \(bias) delayed/noisy settling", settledOK)
            check("bias \(bias) correction rate", rateOK)
            check("bias \(bias) converges by 90s", tail.prefix(11).allSatisfy { abs($0 - 258) <= 3 })
            check("bias \(bias) remains stable", tail.allSatisfy { abs($0 - 258) <= 3 })
        }

        func adapted() -> PowerMatcher {
            var matcher = PowerMatcher()
            for second in 0...30 {
                _ = matcher.update(target: 258, pedalWatts: 270, cadence: 85, now: Double(second))
            }
            return matcher
        }
        let unsafe: [(Int?, Int?)] = [(nil, 85), (270, nil), (270, 49), (0, 85), (128, 85), (388, 85), (-1, 85), (Int.max, 85)]
        for (index, sample) in unsafe.enumerated() {
            var matcher = adapted()
            check("unsafe \(index) immediately nominal", matcher.update(target: 258, pedalWatts: sample.0, cadence: sample.1, now: 31) == 258)
            _ = matcher.update(target: 258, pedalWatts: sample.0, cadence: sample.1, now: 40)
            var nominal = true
            for second in 41...50 {
                if matcher.update(target: 258, pedalWatts: 246, cadence: 85, now: Double(second)) != 258 { nominal = false }
            }
            check("unsafe \(index) ten fresh seconds", nominal)
            check("unsafe \(index) clears smoothing", matcher.update(target: 258, pedalWatts: 246, cadence: 85, now: 51) == 260)
        }
        var matcher = adapted()
        matcher.reset()
        check("explicit reset", matcher.update(target: 258, pedalWatts: 270, cadence: 85, now: 31) == 258)
        matcher = adapted()
        check("target change", matcher.update(target: 300, pedalWatts: 312, cadence: 85, now: 31) == 300)
        for second in 32...50 {
            let target = 300 + second
            check("ramp \(second)", matcher.update(target: target, pedalWatts: target + 12, cadence: 85, now: Double(second)) == target)
        }
        matcher = adapted()
        check("call gap resets", matcher.update(target: 258, pedalWatts: 270, cadence: 85, now: 40) == 258)
        matcher = adapted()
        check("clock rollback resets", matcher.update(target: 258, pedalWatts: 270, cadence: 85, now: 20) == 258)
        for time in [Double.nan, Double.infinity, -Double.infinity] {
            matcher = adapted()
            check("invalid clock", matcher.update(target: 258, pedalWatts: 270, cadence: 85, now: time) == 258)
        }
        for target in [30, 31, 100, 199, 258, 1499, 1500] {
            for direction in [-1, 1] {
                matcher.reset()
                let power = Int(Double(target) * (direction > 0 ? 0.6 : 1.4))
                let limit = min(30, Int(Double(target) * 0.15))
                let expected = min(1500, max(30, target + direction * limit))
                var command = target
                var bounded = true
                for second in 0...300 {
                    command = matcher.update(target: target, pedalWatts: power, cadence: 50, now: Double(second))
                    bounded = bounded && (30...1500).contains(command) && abs(command - target) <= limit
                }
                check("bounds \(target)/\(direction)", bounded && command == expected)
            }
        }
        for error in -2...2 {
            matcher.reset()
            var unchanged = true
            for second in 0...120 {
                unchanged = unchanged && matcher.update(target: 258, pedalWatts: 258 + error, cadence: 85, now: Double(second)) == 258
            }
            check("deadband \(error)", unchanged)
        }
        matcher.reset()
        check("low target clamp", matcher.update(target: Int.min, pedalWatts: nil, cadence: nil, now: 0) == 30)
        check("high target clamp", matcher.update(target: Int.max, pedalWatts: nil, cadence: nil, now: 1) == 1500)
        print(failures == 0 ? "POWER MATCHER ALL PASSED" : "POWER MATCHER \(failures) FAILED")
        return failures == 0
    }
}

