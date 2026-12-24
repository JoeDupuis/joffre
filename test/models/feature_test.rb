require "test_helper"

class FeatureTest < ActiveSupport::TestCase
  setup { @hats = features(:christmas_hats) }

  test "on for everyone includes visitors who are signed out" do
    @hats.switch(true)

    assert Feature.on?(:christmas_hats)
    assert Feature.on?(:christmas_hats, users(:one))
  end

  test "on for chosen players only" do
    assert_equal 1, @hats.add([ users(:one) ])
    assert_equal 0, @hats.add([ users(:one) ])

    assert Feature.on?(:christmas_hats, users(:one))
    assert_not Feature.on?(:christmas_hats, users(:two))
    assert_not Feature.on?(:christmas_hats)
  end

  test "a switch nobody has touched is off" do
    @hats.destroy!

    assert_not Feature.on?(:christmas_hats, users(:one))
    assert Feature.named("christmas_hats").persisted?
    assert_raises(ActiveRecord::RecordNotFound) { Feature.named("something_else") }
  end

  test "turns off by itself after its last day, for chosen players too" do
    @hats.update!(everyone: true, ends_on: "2027-01-06")
    @hats.add([ users(:one) ])
    zone = ActiveSupport::TimeZone[Feature::TIME_ZONE]

    travel_to(zone.local(2027, 1, 6, 22)) { assert Feature.on?(:christmas_hats) }
    travel_to zone.local(2027, 1, 7, 2) do
      assert_not Feature.on?(:christmas_hats)
      assert_not Feature.on?(:christmas_hats, users(:one))
    end
  end

  test "turning it back on after its last day drops the old date" do
    @hats.update!(everyone: true, ends_on: "2027-01-06")

    travel_to Time.utc(2027, 12, 1) do
      @hats.switch(false)
      assert_equal Date.new(2027, 1, 6), @hats.ends_on
      @hats.switch(true)
      assert Feature.on?(:christmas_hats)
      assert_nil @hats.ends_on
    end
  end

  test "a new date or player does not bring an ended switch back for everyone" do
    [ -> { @hats.end_on("2028-01-06") }, -> { @hats.add([ users(:one) ]) } ].each do |change|
      @hats.update!(everyone: true, ends_on: "2027-01-06")

      travel_to Time.utc(2027, 12, 1) do
        change.call
        assert_not Feature.on?(:christmas_hats)
      end
    end
    travel_to(Time.utc(2027, 12, 1)) { assert Feature.on?(:christmas_hats, users(:one)) }
  end
end
