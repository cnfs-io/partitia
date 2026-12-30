module Partitia
  module Anfs
    # The config is wrong (an unknown grant, an exec: url)
    class ConfigurationError < StandardError; end

    # anfs-model's and the SDK's errors, as the HTTP status a request that let one through
    # answers (rescue_responses, engine.rb): by class name, each subclass named, as Rails looks
    # them up
    RESCUE_RESPONSES = {
      "Anfs::Model::RecordNotFound" => :not_found,
      "Anfs::Model::StoreNotReachable" => :not_found,
      "Anfs::Model::UnknownFilter" => :bad_request,
      "Anfs::Model::RecordInvalid" => :unprocessable_content,
      "Anfs::Model::StaleObjectError" => :conflict,
      "Anfs::SDK::NotFound" => :not_found,
      "Anfs::SDK::NoStore" => :not_found,
      "Anfs::SDK::Refused" => :forbidden,
      "Anfs::SDK::Unauthorized" => :forbidden,
      "Anfs::SDK::InvalidParams" => :bad_request,
      "Anfs::SDK::UsedWrongly" => :bad_request,
      "Anfs::SDK::Stale" => :conflict,
      "Anfs::SDK::ConnectionError" => :service_unavailable,
      "Anfs::SDK::Timeout" => :service_unavailable,
      "Anfs::SDK::Incompatible" => :service_unavailable
    }.freeze
  end
end
