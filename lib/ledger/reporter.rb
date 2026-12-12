# frozen_string_literal: true

module Ledger
  # Renders a Report as plain text: one block per day, then the final view.
  module Reporter
    module_function

    def render(report)
      out = []
      report.snapshots.each { out.concat(day_block(report, _1)) }
      out.concat(final_view(report))
      out.join("\n")
    end

    def day_block(report, snap)
      lines = ["", "=" * 72, "DAY #{snap.day}", "=" * 72, "Closing ledger balance (value date <= #{snap.day}, as known end of day #{snap.day}):"]
      snap.balances.each do |id, b|
        cur = report.account(id).currency
        lines << format("  %-8s %s  ledger %12s   holds %10s   available %12s", id, cur, b[:ledger], b[:holds], b[:available])
      end

      lines << "Fee assessments and postings booked today:"
      if snap.postings.empty?
        lines << "  none"
      else
        snap.postings.each do |e|
          lines << format("  %-4s %-8s %-10s %10s %s  value date %d  (%s)", e.id, e.account, e.kind.to_s.upcase,
                          e.amount, report.account(e.account).currency, e.value_date, e.memo)
        end
      end

      lines << "Authorization states:"
      if snap.auths.empty?
        lines << "  none"
      else
        snap.auths.each do |id, t|
          lines << format("  %-7s %-9s %10s  (%s)", id, t.state.to_s.upcase, t.amount, t.detail)
        end
      end

      lines << "Errors:"
      lines.concat(snap.errors.empty? ? ["  none"] : snap.errors.map { "  #{_1}" })
      unless snap.warnings.empty?
        lines << "Warnings:"
        lines.concat(snap.warnings.map { "  #{_1}" })
      end
      lines
    end

    def final_view(report)
      last = report.window.last
      lines = ["", "=" * 72, "FINAL VIEW BY VALUE DATE (as known end of day #{last}, before capitalization)", "=" * 72]
      report.interest.each do |id, res|
        cur = report.account(id).currency
        lines << "#{id} (#{cur})   day   close          exact accrual (minor units)   booked accrual"
        res.days.each do |d|
          lines << format("               %2d   %12s   %-28s   %s", d, res.closes[d], fmt_rational(res.exact[d]), res.accruals[d])
        end
        lines << format("               capitalized as one credit on day %d: %s %s (sum of booked accruals %s)",
                        last, res.entry&.amount || Money.zero(cur), cur, res.total)
        lines << ""
      end
      lines
    end

    def fmt_rational(r) = r.denominator == 1 ? r.numerator.to_s : format("%d/%d (%.4f)", r.numerator, r.denominator, r.to_f)
  end
end
