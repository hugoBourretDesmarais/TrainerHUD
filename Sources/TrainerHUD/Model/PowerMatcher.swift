import Foundation

struct PowerMatcher {
    private var target: Int?
    private var validSince: TimeInterval?
    private var lastSample: TimeInterval?
    private var lastCorrection: TimeInterval?
    private var smoothedPower: Double?
    private var correction = 0

    mutating func reset() {
        self = PowerMatcher()
    }

    mutating func update(target: Int, pedalWatts: Int?, cadence: Int?, now: TimeInterval) -> Int {
        let nominal = min(1500, max(30, target))
        guard now.isFinite, let pedalWatts, let cadence, cadence >= 50,
              Double(pedalWatts) >= Double(nominal) * 0.5,
              Double(pedalWatts) <= Double(nominal) * 1.5 else {
            reset()
            return nominal
        }

        if self.target != target || lastSample.map({ now < $0 || now - $0 > 3 }) == true {
            reset()
        }
        self.target = target
        guard let previousTime = lastSample, let previousPower = smoothedPower,
              let validSince else {
            self.validSince = now
            lastSample = now
            smoothedPower = Double(pedalWatts)
            return nominal
        }
        let elapsed = now - previousTime
        guard elapsed > 0 else { return nominal + correction }
        let alpha = 1 - exp(-elapsed / 5)
        let filtered = previousPower + alpha * (Double(pedalWatts) - previousPower)
        smoothedPower = filtered
        lastSample = now

        guard now - validSince >= 10,
              lastCorrection.map({ now - $0 >= 5 }) ?? true else {
            return nominal + correction
        }
        lastCorrection = now
        let error = Double(nominal) - filtered
        if abs(error) > 2 {
            let step = min(2, max(1, Int((abs(error) - 2).rounded())))
            let limit = min(30, Int(Double(nominal) * 0.15))
            let lower = max(-limit, 30 - nominal)
            let upper = min(limit, 1500 - nominal)
            correction = min(upper, max(lower, correction + (error > 0 ? step : -step)))
        }
        return nominal + correction
    }
}
