package com.watabou.utils;

using com.watabou.utils.ArrayExtender;

class MarkovChain<T> {

	private var keys			: Array<T>;
	private var values			: Array<FollowUp<T>>;
	private var startFollowUp	: FollowUp<T>;

	public function new() {
		keys = [];
		values = [];
		startFollowUp = new FollowUp<T>();
	}

	public function addSample( sample:Array<T> ) {
		var prev:T = null;
		for (i in 0...sample.length) {
			var cur = sample[i];
			addCase( prev, cur );
			prev = cur;
		}
		addCase( prev, null );
	}

	private function addCase( a:T, b:T ) {
		if (a == null) {
			startFollowUp.observe( b );
			return;
		}
		var idx = keys.indexOf( a );
		var followUp:FollowUp<T>;
		if (idx == -1) {
			followUp = new FollowUp<T>();
			keys.push( a );
			values.push( followUp );
		} else {
			followUp = values[idx];
		}

		followUp.observe( b );
	}

	public function generate():Array<T> {
		var result:Array<T> = [];

		var state:T = null;
		while (true) {
			state = getNext( state );
			if (state == null || isTerminal( state ))
				break;
			result.push( state );
		}

		return result;
	}

	public function getNext( a:T ):T {
		if (a == null)
			return startFollowUp.get();
		var idx = keys.indexOf( a );
		return idx != -1 ? values[idx].get() : null;
	}

	public var isTerminal = function( state:T ) { return false; };
}

private class FollowUp<T> {
	public var states	: Array<T> = [];
	public var weights	: Array<Float> = [];

	public function new() {};

	public function observe( state:T ) {
		var index = states.indexOf( state );
		if (index == -1) {
			states.push( state );
			weights.push( 1 );
		} else
			weights[index]++;
	}

	public function get():T return states.weighted( weights );
}

