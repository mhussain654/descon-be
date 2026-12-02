# frozen_string_literal: true

# Shared by the Contact SMS controllers: the developer-only authorization and
# policy scope, and simple page[number]/page[size] pagination.
module AdminContactSmsHandling
  extend ActiveSupport::Concern

  DEFAULT_PAGE_SIZE = 50
  MAX_PAGE_SIZE = 100

  private

  def authorize_contact_sms(action = "#{action_name}?")
    authorize(::SmsContact, action.to_sym, policy_class: ::Admin::SmsContactPolicy)
  end

  def contact_sms_scope(model)
    policy_scope(model, policy_scope_class: ::Admin::SmsContactPolicy::Scope)
  end

  # [records on the requested page, pagination meta].
  def paginated(scope)
    page = positive_param(:number) || 1
    size = positive_param(:size) || DEFAULT_PAGE_SIZE
    raise InvalidQueryParameterError.new(field: 'page.size') if size > MAX_PAGE_SIZE

    total = scope.count
    [scope.offset((page - 1) * size).limit(size).to_a,
     { page:, per_page: size, total_count: total, total_pages: (total.to_f / size).ceil }]
  end

  def positive_param(name)
    value = params.dig(:page, name)
    return if value.blank?

    number = Integer(value, exception: false)
    number&.positive? ? number : raise(InvalidQueryParameterError.new(field: "page.#{name}"))
  end
end
