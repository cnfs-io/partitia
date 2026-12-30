require "test_helper"

class PlaceTest < ActiveSupport::TestCase
  test "a resource's name ends the space path (anfs-r569a)" do
    place = Place.parse("/anfs/marketing/items/anfs-x1")

    assert_equal "anfs", place.org
    assert_equal "anfs/marketing", place.space
    assert_equal "items", place.resource
    assert_equal [ "anfs-x1" ], place.rest
    refute_predicate place, :root?
  end

  test "the organisation's own pages are its root space's" do
    place = Place.parse("/anfs/items")

    assert_equal "anfs", place.space
    assert_predicate place, :root?
    assert_equal "/anfs/documents", place.path("documents")
  end

  test "a document's path keeps its slashes" do
    place = Place.parse("/anfs/documents/adr/0001-x.md")

    assert_equal %w[adr 0001-x.md], place.rest
    assert_equal "/anfs/documents/adr/0001-x.md", place.path("documents", *place.rest)
  end

  test "the trail: the organisation, then each sub-space" do
    assert_equal [ [ "acme", "/acme" ], [ "clients", "/acme/clients" ], [ "x", "/acme/clients/x" ] ],
                 Place.parse("/acme/clients/x/items").trail
  end

  test "nothing to read" do
    assert_nil Place.parse("/")
  end
end
