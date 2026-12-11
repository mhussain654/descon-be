# frozen_string_literal: true

# `page[number]` and `page[size]`, positive integers, and the pagination block
# a collection response carries.
module PageParameters
  extend ActiveSupport::Concern

  private

  def page_param(name)
    value = params.dig(:page, name)
    return if value.blank?

    number = Integer(value, exception: false)
    number&.positive? ? number : raise(InvalidQueryParameterError.new(field: "page.#{name}"))
  end

  def pagination(page, size, total)
    { page:, per_page: size, total_count: total, total_pages: (total.to_f / size).ceil }
  end
end
