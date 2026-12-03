class Notification < ApplicationRecord
  include Noticed::Model

  belongs_to :actor, class_name: 'User', optional: true
  belongs_to :post, optional: true
end
