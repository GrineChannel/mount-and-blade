extends SceneTree
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var args:=OS.get_cmdline_user_args()
	var script_path: String=args[0] if not args.is_empty() else "res://scripts/battle.gd"
	var roster:Array=[]
	for i in range(40):
		roster.append({"id":i+1,"role":["levy","swordsman","spearman","archer"][i%4]})
	var total_ticks:=0
	var total_usec:=0
	for trial in range(6):
		var field:Node=load(script_path).new()
		field.setup({"id":"perf","roster":roster,"enemies":26,"hp":100,"hero_damage":48,"hero_armor":4,"horse":true,"bow":true,"terrain":"forest"})
		root.add_child(field)
		field.set_physics_process(false)
		var frames:=0
		var start:=Time.get_ticks_usec()
		while not field.ended and frames<900:
			var target:Dictionary=field._nearest(field.hero,1)
			if target.is_empty():break
			var off:Vector3=target.node.position-field.hero.node.position
			field.direction=Vector2(off.x,off.z).normalized() if off.length()>1.8 else Vector2.ZERO
			field.guarding=true
			field.attacking=true
			field._physics_process(1.0/60)
			frames+=1
		total_usec+=Time.get_ticks_usec()-start
		total_ticks+=frames
		print("TRIAL ",trial," ticks=",frames," hp=",field.hero.hp," ended=",field.ended)
		field.free()
	print("BENCH ticks=",total_ticks," total_us=",total_usec," mean_us=",float(total_usec)/total_ticks)
	quit()
