# What this app is, where its data comes from, and what it may do
class HelpController < ApplicationController
  def show
    render Views::Help::Show.new(grant: Partitia::Anfs.config.grant, writable: anfs_writable?)
  end
end
