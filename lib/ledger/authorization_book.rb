# frozen_string_literal: true

module Ledger
  # Authorizations live here, never in the Book: a hold changes available
  # balance but not ledger balance. State is a fold over append-only
  # transitions; nothing is overwritten.
  class AuthorizationBook
    def initialize
      @transitions = []
    end

    def record(**attrs)
      transition = AuthTransition.new(**attrs)
      @transitions << transition
      transition
    end

    def transitions = @transitions.dup.freeze

    def known?(auth_id) = @transitions.any? { |t| t.auth_id == auth_id }

    def history(auth_id, known_by: Float::INFINITY)
      @transitions.select { |t| t.auth_id == auth_id && t.booking_day <= known_by }
    end

    def state(auth_id, known_by: Float::INFINITY) = history(auth_id, known_by:).last&.state

    def hold_amount(auth_id) = history(auth_id).find { |t| t.state == :active }&.amount

    def auth_ids(known_by: Float::INFINITY)
      @transitions.select { |t| t.booking_day <= known_by }.map(&:auth_id).uniq
    end

    def active_holds(account, known_by:)
      auth_ids(known_by:)
        .select { |id| history(id).first.account == account.id && state(id, known_by:) == :active }
        .sum(Money.zero(account.currency)) { |id| hold_amount(id) }
    end
  end
end
