class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # A multi-tenant host, as partitia:tenanted:install wires one.
  tenanted "tenant"
end
