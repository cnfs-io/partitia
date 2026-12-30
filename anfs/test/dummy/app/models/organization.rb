# An organisation: the first segment of wsm's spaces (anfs, anfs/marketing; cnfs/partitia), with
# its root space when it has one (the space named as the organisation) and the rest under it.
class Organization < Data.define(:name, :spaces)
  COOKIE = "anfs_org"

  class << self
    # Every organisation wsm knows, by name
    def all
      spaces = ReadCache.fetch("wsm.space.list") { Anfs::Space.all.to_a }
      spaces.group_by { it.organization }.sort_by(&:first).map { |name, list| new(name:, spaces: list.sort_by(&:space)) }
    end

    def find(name) = all.find { it.name == name.to_s } || raise(Anfs::Model::RecordNotFound, "no organisation #{name}")

    def find_by(name:) = all.find { it.name == name.to_s }
  end

  # The root space (anfs), nil when the organisation has none (cnfs: only cnfs/partitia, ...)
  def root = spaces.find { it.space == name }

  # Its spaces directly under space (a wsm name): anfs/marketing under anfs
  def children(of = name) = spaces.select { it.space.start_with?("#{of}/") && it.space.count("/") == of.count("/") + 1 }

  def space(full) = spaces.find { it.space == full }

  def installed = spaces.select { it.id.present? && it.status != "not installed" }

  def path = "/#{name}"

  def initial = name.first.upcase
end
