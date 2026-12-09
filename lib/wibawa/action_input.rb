require "active_model"

module Wibawa
  # What was typed for an action declared with `fields:`. Only the declared
  # names are kept, whatever was sent. Text is stripped and a field left
  # empty is nil; a :boolean field is true or false. A field not sent at all
  # takes its `default:` (so the page opens with it, and an MCP call may leave it out).
  class ActionInput
    include ActiveModel::Model # errors, and what a form builder asks of its object

    def initialize(action, sent)
      super()
      sent = sent.respond_to?(:to_unsafe_h) ? sent.to_unsafe_h : sent
      sent = {} unless sent.is_a?(Hash)
      sent = sent.transform_keys(&:to_s)
      @fields = action.fields
      @values = @fields.to_h do |field|
        value = sent.key?(field.name.to_s) ? sent[field.name.to_s] : field.options[:default]
        [ field.name, clean(field, value) ]
      end
    end

    # { notes: "…", reason: nil }: what the action's block is given.
    def to_h = @values.dup

    # For the audit log: the fields that were filled in, or nil.
    def given = @values.compact.presence

    # False, with an error on each, when a required field was left empty.
    def complete?
      errors.clear
      @fields.each { |field| errors.add(field.name, :blank) if field.options[:required] && @values[field.name].nil? }
      errors.empty?
    end

    def respond_to_missing?(name, include_private = false) = @values.key?(name) || super
    def method_missing(name, *) = @values.key?(name) ? @values[name] : super

    private

    def clean(field, value)
      return ActiveModel::Type::Boolean.new.cast(value) || false if field.as.to_s == "boolean"
      return nil if value.is_a?(Hash) || value.is_a?(Array)

      value.to_s.strip.presence
    end
  end
end
