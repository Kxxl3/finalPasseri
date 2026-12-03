class Notification < ApplicationRecord
  include Noticed::Model

  belongs_to :actor, class_name: 'User', optional: true
  belongs_to :post, optional: true
  belongs_to :pio, optional: true
end
