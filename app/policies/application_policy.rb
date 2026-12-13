# frozen_string_literal: true

class ApplicationPolicy
  attr_reader :user, :record

  def initialize(user, record)
    @user = user
    @record = record
  end

  def index?
    false
  end

  def show?
    false
  end

  def create?
    false
  end

  def new?
    create?
  end

  def update?
    false
  end

  def edit?
    update?
  end

  def destroy?
    false
  end

  private

  def staff_authenticated?
    user.present? && user.authorization_active?
  end

  def permission_granted?(permission_code)
    staff_authenticated? && user.permission?(permission_code)
  end

  # Whether the two-step document approval is on (App Settings `document_approval`)
  # and this person makes the final decision in it.
  def document_approver?
    permission_granted?('manage_candidate_documents') && permission_granted?('approve_candidate_documents') &&
      two_step_approval?
  end

  # The first step: everyone who reviews documents marks them ready while two-step approval is on.
  def document_checker?
    permission_granted?('manage_candidate_documents') && two_step_approval?
  end

  def two_step_approval? = AppFeatureSetting.enabled?(:document_approval)

  def self_record?
    user.present? && record == user
  end

  class Scope
    def initialize(user, scope)
      @user = user
      @scope = scope
    end

    def resolve
      raise NoMethodError, "You must define #resolve in #{self.class}"
    end

    private

    attr_reader :user, :scope

    def staff_authenticated?
      user.present? && user.authorization_active?
    end

    def permission_granted?(permission_code)
      staff_authenticated? && user.permission?(permission_code)
    end

    # The countries or campaigns this person covers (Access::DataScope).
    def data_scope = @data_scope ||= Access::DataScope.new(user)
  end
end
